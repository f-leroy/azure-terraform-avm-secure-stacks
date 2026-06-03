# GitHub Actions OIDC Setup

Deploy this stack via GitHub Actions with **zero secrets** using OpenID Connect federation.

## Why OIDC?

- **No long-lived credentials** stored in GitHub secrets
- **Per-environment isolation** (dev / staging / prod use different identities)
- **Auditable** via Azure AD sign-in logs
- **Standard** since 2023, recommended by Microsoft and HashiCorp

## Prerequisites

```bash
# Install Azure CLI
brew install azure-cli                          # macOS
# or: https://learn.microsoft.com/cli/azure/install-azure-cli

# Install GitHub CLI
brew install gh                                 # macOS
# or: https://cli.github.com

# Login
az login
gh auth login
```

## Configuration variables

Set these once at the top of your terminal session:

```bash
export GH_ORG="your-github-org"
export GH_REPO="your-repo-name"
export APP_NAME="aethronops-${GH_REPO}-deploy"
export SUBSCRIPTION_ID=$(az account show --query id -o tsv)
export TENANT_ID=$(az account show --query tenantId -o tsv)
```

## Step 1 — Create the Azure AD application

```bash
APP_ID=$(az ad app create --display-name "$APP_NAME" --query appId -o tsv)
echo "Created app: $APP_ID"
```

> This creates an application in your Microsoft Entra ID tenant. Think of it as the "identity" GitHub Actions will use to authenticate to Azure.

## Step 2 — Create the service principal

```bash
az ad sp create --id "$APP_ID"
```

> A service principal is the runtime instance of the application. The application is the definition; the service principal is what actually authenticates and gets permissions.

## Step 3 — Assign permissions

The simplest setup: give Contributor on a single resource group.

```bash
RG_NAME="rg-myproject-prod-frc"   # adapt to your stack RG
az role assignment create \
  --role Contributor \
  --assignee "$APP_ID" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/$RG_NAME"
```

> **Best practice:** scope the role to a single RG, not the whole subscription. Limits the blast radius if the GitHub token is ever compromised.

If you also need to create the RG itself, use subscription scope (less secure):
```bash
az role assignment create \
  --role Contributor \
  --assignee "$APP_ID" \
  --scope "/subscriptions/$SUBSCRIPTION_ID"
```

## Step 4 — Create federated credentials

You need ONE federated credential per GitHub environment.

### For the `development` environment

```bash
cat > /tmp/cred-dev.json <<EOF
{{
  "name": "github-development",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:$GH_ORG/$GH_REPO:environment:development",
  "audiences": ["api://AzureADTokenExchange"]
}}
EOF
az ad app federated-credential create --id "$APP_ID" --parameters @/tmp/cred-dev.json
```

### For the `production` environment

```bash
cat > /tmp/cred-prod.json <<EOF
{{
  "name": "github-production",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:$GH_ORG/$GH_REPO:environment:production",
  "audiences": ["api://AzureADTokenExchange"]
}}
EOF
az ad app federated-credential create --id "$APP_ID" --parameters @/tmp/cred-prod.json
rm -f /tmp/cred-dev.json /tmp/cred-prod.json
```

> The `subject` field is the magic — it tells Azure: "trust this GitHub repo + environment to request tokens for this app". Without a matching subject, Azure rejects the token request.

## Step 5 — Create GitHub Environments

```bash
# Development environment (no approval gate)
gh api -X PUT "/repos/$GH_ORG/$GH_REPO/environments/development" \
  --silent

# Production environment (with approval — set wait_timer to add a delay)
gh api -X PUT "/repos/$GH_ORG/$GH_REPO/environments/production" \
  -F "wait_timer=0" \
  --silent
```

To add reviewers (recommended for production):
```bash
# Get your GitHub user ID
MY_USER_ID=$(gh api /user --jq .id)

# Add yourself as required reviewer for production
gh api -X PUT "/repos/$GH_ORG/$GH_REPO/environments/production" \
  --raw-field "reviewers=[{\"type\":\"User\",\"id\":${MY_USER_ID}}]"
```

## Step 6 — Push secrets to GitHub

The workflows expect three secrets per environment:

```bash
# Development environment
gh secret set AZURE_CLIENT_ID       --env development --body "$APP_ID"      --repo "$GH_ORG/$GH_REPO"
gh secret set AZURE_TENANT_ID       --env development --body "$TENANT_ID"   --repo "$GH_ORG/$GH_REPO"
gh secret set AZURE_SUBSCRIPTION_ID --env development --body "$SUBSCRIPTION_ID" --repo "$GH_ORG/$GH_REPO"

# Production environment
gh secret set AZURE_CLIENT_ID       --env production --body "$APP_ID"      --repo "$GH_ORG/$GH_REPO"
gh secret set AZURE_TENANT_ID       --env production --body "$TENANT_ID"   --repo "$GH_ORG/$GH_REPO"
gh secret set AZURE_SUBSCRIPTION_ID --env production --body "$SUBSCRIPTION_ID" --repo "$GH_ORG/$GH_REPO"
```

> Note: these are *not* really secrets (they're GUIDs that don't grant access on their own), but GitHub stores them per-environment for cleanliness and to make them visible to workflows.

## Step 7 — Verify the setup

```bash
# Check the federated credentials are registered
az ad app federated-credential list --id "$APP_ID" -o table

# Check the role assignment
az role assignment list --assignee "$APP_ID" -o table

# Check the GitHub secrets
gh secret list --env development --repo "$GH_ORG/$GH_REPO"
gh secret list --env production --repo "$GH_ORG/$GH_REPO"
```

## Step 8 — Trigger your first deploy

```bash
# Push the stack code
git add .
git commit -m "feat: initial deploy"
git push origin main

# Watch the workflow
gh run watch
```

The dev workflow will run automatically on push. The prod workflow will require approval in the GitHub Environments tab.

## Where everything lives — quick reference

| What | Where | Command to inspect |
|------|-------|--------------------|
| App registration | Microsoft Entra ID | `az ad app show --id $APP_ID` |
| Federated credentials | Microsoft Entra ID | `az ad app federated-credential list --id $APP_ID` |
| Role assignment | Azure RBAC | `az role assignment list --assignee $APP_ID` |
| GitHub Environment | GitHub repo | `gh api /repos/$GH_ORG/$GH_REPO/environments` |
| GitHub secret | GitHub repo | `gh secret list --env production` |

## Troubleshooting

### `Error: AADSTS700016: Application not found`
The app registration doesn't exist. Re-run Step 1 and double-check `$APP_ID`.

### `Error: AADSTS70021: No matching federated identity record found`
The federated credential `subject` doesn't match. Check your environment name in the workflow matches the `subject` in Step 4. Common mistakes:
- Workflow uses `environment: prod` but federated credential is `environment:production`
- Repo name has changed since you set up the credential
- You set up credential for `branch:main` but workflow uses `environment:`

### `Error: 403 InsufficientScope`
The service principal doesn't have permissions. Re-check Step 3.

### Workflow runs but `terraform apply` fails with quota errors
This is an Azure quota issue, not OIDC. Check `az vm list-usage --location <region>`.

## Cleanup (if you need to start over)

```bash
# Delete the role assignment
az role assignment delete --assignee "$APP_ID" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/$RG_NAME"

# Delete the app registration (this also deletes the SP and federated credentials)
az ad app delete --id "$APP_ID"

# Delete GitHub environments
gh api -X DELETE "/repos/$GH_ORG/$GH_REPO/environments/development"
gh api -X DELETE "/repos/$GH_ORG/$GH_REPO/environments/production"
```

## Further reading

- [Microsoft — Configure OIDC federation](https://learn.microsoft.com/en-us/azure/developer/github/connect-from-azure-openid-connect)
- [GitHub — About security hardening with OIDC](https://docs.github.com/en/actions/deployment/security-hardening-your-deployments/about-security-hardening-with-openid-connect)
- [HashiCorp — Azure OIDC](https://developer.hashicorp.com/terraform/tutorials/cloud/github-actions)
