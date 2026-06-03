# INSTALL — container-apps-postgresql (production)

This document is the **single source of truth** for installing this pack end-to-end.
Follow the path that matches your goal: **dev** for local experimentation, **prod**
for a production deployment via GitHub Actions + OIDC with a proper plan-then-approve
gate.

> Everything below is copy-pasteable. No portal clicks unless explicitly noted.

---

## 0. Prerequisites (everyone, dev or prod)

### 0.1 Tooling

| Tool | Minimum version | Install |
|---|---|---|
| Azure CLI | 2.61+ | `brew install azure-cli` or https://learn.microsoft.com/cli/azure/install-azure-cli |
| Terraform | 1.12.0+ | `brew install terraform` or https://developer.hashicorp.com/terraform/downloads |
| GitHub CLI | 2.40+ (prod only) | `brew install gh` or https://cli.github.com |
| jq (optional) | 1.6+ | `brew install jq` |

### 0.2 Azure sub + login

```bash
az login
az account set --subscription <your-subscription-id>
SUB=$(az account show --query id -o tsv)
TENANT=$(az account show --query tenantId -o tsv)
```

### 0.3 Permissions required on the subscription

Your user (or the service principal for CI/CD) must have:

- **Contributor** on the subscription (or target RG)
- **Role Based Access Control Administrator** on the subscription (to create role_assignments for Managed Identities)
- **Application Administrator** in Entra ID (to create SP + federated credentials — prod only)

### 0.4 Check quotas

```bash
az vm list-usage -l francecentral -o table | grep -E 'Standard|vCPU'
# Azure defaults are usually enough for this pack. If not, request quota increase:
# az support tickets create --ticket-name 'Quota increase' ...
```

---

## Local Test (review before CI/CD)

Use this to review the plan locally BEFORE deploying via CI/CD. You can also apply directly for initial testing on a sandbox subscription.

### A.1 Edit prod tfvars

```bash
cd container-apps-postgresql
vim envs/prod.tfvars
# Fill sections 1-7. Set at minimum:
#   subscription_id = "<your sub>"
#   project_name    = "<max 8 chars, lowercase + hyphens only>"
```

### A.2 Init + plan

```bash
terraform init
terraform plan -var-file=envs/prod.tfvars
# Review the plan carefully. Deploy via CI/CD (Path B) or apply directly for testing:
# terraform apply -var-file=envs/prod.tfvars
```

### A.3 Destroy when done

```bash
terraform destroy -var-file=envs/prod.tfvars
# Purge soft-deleted KVs (90-day retention blocks same-name redeploy):
az keyvault list-deleted --query "[?contains(properties.vaultId, '<project>')].name" -o tsv \
  | xargs -I{} az keyvault purge --name {}
```

---

## Path B — PROD (GitHub Actions + OIDC, ~4 weeks full enterprise)

Production follows the **5-phase enterprise roadmap**. Each phase gates the next.

### Phase 0 — Planning (customer decisions)

See `README.md` Architecture section. Decide: region, project_name, budget,
runner choice (GitHub-hosted OK while `enable_kv_harden=false`, else self-hosted).

### Phase 1 — Prerequisites (one-time, ~30 min)

#### 1.1 Create Entra groups for human operators (OPTIONAL)

> **You can skip this entire step.** All `*_group_object_id` variables default to empty.
> The stack deploys fine without any Entra groups — RBAC assignments are simply not created.
> Come back to this step later when your team needs role-based access.

If you want RBAC for your team (recommended for production), create the groups below.
Roles aligned with Microsoft CAF Identity recommendations.

```bash
ORG=aethron   # your org code (3-8 chars)

# Core groups (4) — recommended for every customer
az ad group create --display-name "$ORG-platform-admins"  --mail-nickname "$ORG-platform-admins"
az ad group create --display-name "$ORG-developers"       --mail-nickname "$ORG-developers"
az ad group create --display-name "$ORG-secret-readers"   --mail-nickname "$ORG-secret-readers"
az ad group create --display-name "$ORG-security-readers" --mail-nickname "$ORG-security-readers"

# Role-specific groups (3) — create only if relevant pack deployed
az ad group create --display-name "$ORG-network-admins" --mail-nickname "$ORG-network-admins"
az ad group create --display-name "$ORG-devops"         --mail-nickname "$ORG-devops"
az ad group create --display-name "$ORG-dba"            --mail-nickname "$ORG-dba"
az ad group create --display-name "$ORG-finops"         --mail-nickname "$ORG-finops"

# Capture the 7 group object IDs for envs/prod.tfvars
for role in platform-admins developers secret-readers security-readers network-admins devops dba finops; do
  GID=$(az ad group show --group "$ORG-$role" --query id -o tsv)
  VAR_NAME=$(echo "$role" | tr '-' '_')_group_object_id
  echo "$VAR_NAME = \"$GID\""
done

# Add yourself to platform-admins (and any other group you operate)
az ad group member add --group "$ORG-platform-admins" --member-id $(az ad signed-in-user show --query id -o tsv)
```

**Roles wired by this stack** (platform-baseline):

| Group | Roles | Scope |
|---|---|---|
| platform-admins | Contributor + Role Based Access Control Administrator + Key Vault Administrator | Platform RG + KV |
| developers | Reader + Key Vault Secrets User | Platform RG + KV |
| secret-readers | Key Vault Secrets User | KV only |
| security-readers | Reader + Security Reader | RG + Subscription |
| network-admins | Network Contributor | Platform RG |
| finops | Cost Management Reader | Subscription |

> **devops** and **dba** groups are wired by the app stacks (app-service-\*, container-apps-\*) and db-admin stacks respectively — not by platform-baseline. Create them only when deploying those stacks.

#### 1.2 Create Service Principal for GitHub Actions OIDC

```bash
PROJECT=container-apps-postgresql
APP_NAME="aethronops-$PROJECT-deploy"

az ad app create --display-name "$APP_NAME"
APP_ID=$(az ad app list --display-name "$APP_NAME" --query '[0].appId' -o tsv)
az ad sp create --id "$APP_ID"
SP_OBJ=$(az ad sp show --id "$APP_ID" --query id -o tsv)

# Role assignments at subscription scope (CAF 2026 least-privilege:
# RBAC Administrator instead of User Access Administrator)
az role assignment create --role "Contributor"                              --assignee "$APP_ID" --scope "/subscriptions/$SUB"
az role assignment create --role "Role Based Access Control Administrator"  --assignee "$APP_ID" --scope "/subscriptions/$SUB"
```

#### 1.3 GitHub repo + federated credential

```bash
GH_OWNER=<your-github-username-or-org>
REPO_NAME="aethronops-$PROJECT-infra"
gh repo create "$GH_OWNER/$REPO_NAME" --private --clone
cd "$REPO_NAME"

# Create the 'production' environment (triggers manual approval on apply)
gh api -X PUT "repos/$GH_OWNER/$REPO_NAME/environments/production" --input - <<< '{}'
gh api -X PUT "repos/$GH_OWNER/$REPO_NAME/environments/production" \
  -f "reviewers[0][type]=User" -F "reviewers[0][id]=$(gh api user --jq .id)"

# TWO federated credentials are required:
#   1. branch ref   — used by the plan job (no environment: gate)
#   2. environment   — used by the apply job (gated by GitHub Environment)
# Without both, one of the two jobs will fail with AADSTS70021.

cat > /tmp/cred-main.json <<EOF
{
  "name": "github-branch-main",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:$GH_OWNER/$REPO_NAME:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}
EOF
az ad app federated-credential create --id "$APP_ID" --parameters @/tmp/cred-main.json

cat > /tmp/cred-prod.json <<EOF
{
  "name": "github-env-production",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:$GH_OWNER/$REPO_NAME:environment:production",
  "audiences": ["api://AzureADTokenExchange"]
}
EOF
az ad app federated-credential create --id "$APP_ID" --parameters @/tmp/cred-prod.json
rm -f /tmp/cred-main.json /tmp/cred-prod.json

# Repository secrets (REPO level, NOT environment level)
# The plan job runs without environment: — it needs repo-scoped secrets.
gh secret set AZURE_CLIENT_ID       --body "$APP_ID"
gh secret set AZURE_TENANT_ID       --body "$TENANT"
gh secret set AZURE_SUBSCRIPTION_ID --body "$SUB"
```

#### 1.4 Create remote state backend (Azure Storage)

```bash
STATE_RG="rg-$PROJECT-tfstate-frc"
STATE_SA="st${PROJECT}tfstate$(openssl rand -hex 2)"

az group create -n "$STATE_RG" -l francecentral

az storage account create -n "$STATE_SA" -g "$STATE_RG" \
  --sku Standard_LRS \
  --min-tls-version TLS1_2 \
  --allow-blob-public-access false \
  --kind StorageV2

az storage container create -n tfstate --account-name "$STATE_SA" --auth-mode login

# RBAC for the SP
SA_ID=$(az storage account show -n "$STATE_SA" -g "$STATE_RG" --query id -o tsv)
az role assignment create --role "Storage Blob Data Contributor" --assignee "$APP_ID" --scope "$SA_ID"

# Fill backend.tf in the repo
cat > backend.tf <<EOF
terraform {
  backend "azurerm" {
    resource_group_name  = "$STATE_RG"
    storage_account_name = "$STATE_SA"
    container_name       = "tfstate"
    key                  = "container-apps-postgresql/terraform.tfstate"
    use_azuread_auth     = true
  }
}
EOF
```

### Phase 2 — First deploy via GitHub Actions

#### 2.1 Commit the pack to your repo

```bash
# Assuming the pack ZIP is already extracted at the repo root
git add .
git commit -m "feat: initial container-apps-postgresql deploy"
git push origin main
```

#### 2.2 Review the plan

- Go to: `https://github.com/$GH_OWNER/$REPO_NAME/actions`
- Click the running workflow **Deploy container-apps-postgresql (prod)**
- Wait for the **plan** job to finish (~2-3 min)
- Read the **Plan summary** at the top of the run page
- Inspect: resource counts, any unexpected `destroy`, any `forces replacement`

#### 2.3 Approve the apply

- When the plan job succeeds, an **apply** job appears with status "Waiting"
- Click **Review deployments** → check `production` → **Approve and deploy**
- Apply runs (30-45 min)

### Phase 3 — Post-deploy verification

```bash
# Run the verification script shipped with this pack (if present)
./qa/verify-container-apps-postgresql.sh <your-project-name> 2>&1 || true

# Or manual spot-check:
az group show -n "rg-$ORG-*-$PROJECT-prod-frc-001" --query provisioningState
az resource list -g "rg-$ORG-*-$PROJECT-prod-frc-001" --query "length(@)"
```

### Phase 4 — Ongoing ops

- Monthly: review FinOps workbook (budget alerts via email)
- Quarterly: run DBA runbooks (if db-admin pack attached)
- After stabilization (2-4 weeks): flip `enable_kv_harden=true` + switch to self-hosted runner


---

## Destroy (clean slate)

```bash
# Terraform destroy
terraform destroy -var-file=envs/prod.tfvars

# Purge soft-deleted KVs (90-day retention blocks same-name redeploy)
az keyvault list-deleted --query "[?contains(properties.vaultId, '$PROJECT')].name" -o tsv \
  | xargs -I{} az keyvault purge --name {}
```

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Key Vault name already in taken` | soft-deleted KV from prior deploy | `az keyvault purge` or change project_name |
| `Resource already exists` | state drift (state empty but Azure has resources) | Import or destroy out-of-band resources |
| `403 on Key Vault from runner` | `enable_kv_harden=true` with GitHub-hosted runner | Switch to self-hosted or temporarily set false |
| `VnetReplicationToPrimaryNetworkBlocked` (PG Flex HA) | NSG rule, missing `Microsoft.Storage` SE, or VNet lock | See wiki `erreurs/pg-flex-ha-needs-storage-service-endpoint` |
| Plan shows destroy on platform resources | Wrong `tfstate` key or using dev tfvars in prod | Verify `backend.tf` key and `envs/prod.tfvars` |

For anything else: `README.md` section "Troubleshooting" or file an issue.
