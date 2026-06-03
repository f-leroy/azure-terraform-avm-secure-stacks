# Azure Terraform AVM Secure Stacks

> Production-grade Azure Terraform stacks built exclusively on **[Azure Verified Modules (AVM)](https://aka.ms/avm)**, with passwordless Entra ID, Microsoft Cloud Security Benchmark defaults, and apply-validated on real Azure subscriptions.

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.9-844FBA?logo=terraform&logoColor=white)
![Provider](https://img.shields.io/badge/azurerm-~%3E%204.0-0078D4?logo=microsoftazure&logoColor=white)
![AVM Modules](https://img.shields.io/badge/AVM%20modules-21%20unique-0078D4?logo=microsoftazure&logoColor=white)
![Stacks](https://img.shields.io/badge/Stacks-9%20production-success)
![License](https://img.shields.io/badge/License-Apache%202.0-blue)
![Status](https://img.shields.io/badge/Apply--validated-Azure%20MSDN-green)

---

## TL;DR

Nine fully-wired Terraform stacks for Azure — Web App or Container Apps × PostgreSQL / SQL / Cosmos DB / MongoDB, plus a shared platform baseline (hub network, Log Analytics, Key Vault, audit storage, policies). All resources are composed from official Microsoft **Azure Verified Modules**, configured with 2026 security defaults: passwordless Entra authentication, private endpoints, customer-managed audit storage, Defender for SQL, server auditing routed to Log Analytics, resource locks, and policy assignments enforcing TLS 1.2 / HTTPS-only / deny-public-IP / tag requirements.

Every stack was applied end-to-end on a real Azure subscription before publication. The exact apply counts and smoke-test results are documented per stack — no “should work” claims.

---

## Stack Catalog

| Stack | Compute | Database | Resources | AVM bricks | Apply MSDN | Smoke |
|---|---|---|---|---|---|---|
| [`platform-baseline`](./platform-baseline) | — | — | 79 | 12 | ✅ 79/79 | n/a |
| [`app-service-postgresql`](./app-service-postgresql) | App Service (Linux) | PostgreSQL Flexible | 59 | 12 | ✅ 59/59 | n/a |
| [`app-service-sql`](./app-service-sql) | App Service (Linux) | Azure SQL Database | 49 | 12 | ✅ 49/49 | 15/16 |
| [`app-service-cosmosdb`](./app-service-cosmosdb) | App Service (Linux) | Cosmos DB (SQL API) | 48 | 11 | ✅ 48/48 | 10/10 |
| [`app-service-mongodb`](./app-service-mongodb) | App Service (Linux) | Cosmos DB for MongoDB (vCore) | 50 | 14 | ✅ 50/50 | 9/9 |
| [`container-apps-postgresql`](./container-apps-postgresql) | Container Apps | PostgreSQL Flexible | 49 | 12 | ✅ 49/49 | n/a |
| [`container-apps-sql`](./container-apps-sql) | Container Apps | Azure SQL Database | 40 | 12 | ✅ 40/40 | 16/16 |
| [`container-apps-cosmosdb`](./container-apps-cosmosdb) | Container Apps | Cosmos DB (SQL API) | 39 | 11 | ✅ 39/39 | 10/10 |
| [`container-apps-mongodb`](./container-apps-mongodb) | Container Apps | Cosmos DB for MongoDB (vCore) | 44 | 14 | ✅ 44/44 | 9/9 |

> **MySQL stacks** are not included in this release. The engine code is validated, but the production-grade MySQL stack was not applied successfully end-to-end on the test subscription used for validation. It will be added once retested on a region with stable MySQL Flexible Server + App Service Plan availability.

---

## What You Get per Stack

Each stack ships as a self-contained Terraform root module:

```
<stack-name>/
├── main.tf, networking.tf, identity.tf, keyvault.tf,
│   storage.tf, database.tf, app.tf, monitoring.tf,
│   backup.tf, governance.tf, db-admins.tf, db-alerts.tf,
│   finops.tf, wiring.tf, resource_group.tf,
│   variables.tf, outputs.tf
├── envs/
│   └── prod.tfvars              # Production values, ready to edit
├── backend.tf.example           # Azure Storage remote state template
├── .github/workflows/
│   └── deploy-prod.yml          # GitHub Actions deploy via OIDC
├── manifest.yaml                # Machine-readable stack metadata (AVM modules, frameworks, costs)
├── README.md                    # Stack-specific overview + usage
├── INSTALL.md                   # Step-by-step installation guide
├── SECURITY-POSTURE.md          # Security controls enabled, per resource
├── README-GITHUB-OIDC.md        # GitHub Actions OIDC setup
├── CHANGELOG.md
└── LICENSE                      # Apache 2.0
```

No external dependencies beyond the Terraform Azure provider, official AVM modules from the public Terraform Registry, and the `azuread` / `time` providers.

---

## Quick Start

```bash
# 1. Clone the repo
git clone https://github.com/f-leroy/azure-terraform-avm-secure-stacks.git
cd azure-terraform-avm-secure-stacks/app-service-postgresql

# 2. Authenticate to Azure
az login
az account set --subscription "<your-subscription-id>"

# 3. Read the stack-specific INSTALL.md, edit envs/prod.tfvars, then:
terraform init
terraform plan  -var-file=envs/prod.tfvars
terraform apply -var-file=envs/prod.tfvars
```

Each stack’s `INSTALL.md` walks through every variable, the prerequisites (Entra group for DB admins, OIDC service principal for GitHub Actions, regional SKU availability), and the post-deploy verification commands. **Read it before running `apply`.**

---

## Architecture (per stack)

```
┌──────────────────────────────────────────────────────────────────────┐
│  Resource Group (CAF-named, tagged, resource-locked)                 │
│                                                                      │
│  ┌────────────────┐   ┌────────────────┐   ┌────────────────┐        │
│  │ Virtual Net    │──▶│ Private DNS    │   │ NAT Gateway    │        │
│  │ + NSG + UDR    │   │ Zones          │   │ + Public IP    │        │
│  └───────┬────────┘   └────────────────┘   └────────────────┘        │
│          │                                                            │
│  ┌───────▼────────┐   ┌────────────────┐   ┌────────────────┐        │
│  │ App Service /  │   │ Database       │   │ Key Vault      │        │
│  │ Container App  │◀─▶│ (PG/SQL/Cosmos │◀─▶│ (PE, RBAC,     │        │
│  │ (System+UAMI)  │   │ /Mongo)        │   │ Soft-delete)   │        │
│  └───────┬────────┘   └───────┬────────┘   └───────┬────────┘        │
│          │                    │                    │                  │
│          ▼                    ▼                    ▼                  │
│  ┌──────────────────────────────────────────────────────────┐         │
│  │ Log Analytics Workspace (diag settings on every resource)│         │
│  │ Application Insights (workspace-based)                   │         │
│  │ Audit Storage Account (WORM 365d, PE, RBAC only)         │         │
│  │ Backup Vault (geo-redundant, immutable policies)         │         │
│  └──────────────────────────────────────────────────────────┘         │
│                                                                      │
│  Policy Assignments: TLS 1.2 min | HTTPS-only | Deny public IP | Tag │
└──────────────────────────────────────────────────────────────────────┘
```

---

## Security Defaults (Azure 2026)

Applied to every production stack:

- **Passwordless Entra ID authentication** on PostgreSQL (`auth` block + Group admin), Azure SQL (`azureADOnlyAuthentication = true`), Cosmos DB (`local_authentication_disabled = true` + RBAC data plane), MongoDB vCore (individual MI + user registration)
- **Customer-Managed Identity (UAMI)** for app-to-database auth, with Microsoft Graph propagation handled via `time_sleep 180s` before group membership
- **Private Endpoints** on Key Vault, Storage, Database (where AVM supports it)
- **TLS 1.2 minimum** enforced via policy assignment + per-resource configuration
- **Server Auditing → Log Analytics** for SQL Server, with database-level diagnostic settings covering 8 log categories (`SQLSecurityAuditEvents`, `SQLInsights`, `AutomaticTuning`, `QueryStoreRuntimeStatistics`, `QueryStoreWaitStatistics`, `Errors`, `DatabaseWaitStatistics`, `Timeouts`)
- **Defender for SQL** automatically enabled via subscription-level Defender plan (Standard tier)
- **Auto-tuning** on SQL Database (Auto + CreateIndex + DropIndex + ForceLastGoodPlan) via `azapi_resource_action` PATCH workaround
- **PITR 35-day** retention + **LTR P5Y** + **geo-redundant backup** on databases
- **Ledger ON** for Azure SQL (immutable audit trail)
- **Public network access disabled** on every data plane resource
- **Resource locks** (CanNotDelete) on critical resources
- **Policy Assignments** enforcing: TLS 1.2 min / HTTPS-only / Deny public IP / Require tags
- **Audit Storage WORM** with 365-day immutability policy
- **Soft-delete 90 days** on Key Vault

Every stack’s `SECURITY-POSTURE.md` documents which controls are enabled, mapped to MCSB v1 control IDs.

---

## Frameworks Aligned

These stacks apply technical controls aligned with the following frameworks. **They do not certify compliance** — certification is the deployer’s responsibility and depends on operational, organizational, and documentation factors outside the scope of Terraform code.

| Framework | What this code aligns with |
|---|---|
| **Microsoft Cloud Security Benchmark (MCSB) v1** | NS, IM, PA, DP, AM, LT, IR, BR, DS domains |
| **Cloud Adoption Framework (CAF)** | Naming conventions, tagging, resource hierarchy |
| **Well-Architected Framework (WAF)** | Reliability, security, cost, operational excellence pillars |
| **EU NIS2 Directive** | Network segmentation, logging, encryption, IAM controls |
| **EU GDPR / RGPD** | Encryption at rest + in transit, audit logging, data residency, data subject access via audit storage |

> **Disclaimer:** “Aligned with” means the Terraform code applies controls that map to the framework’s technical requirements. It is **not** a certification, and AethronOps makes no compliance guarantee. See per-stack `README.md` for the full disclaimer.

---

## Azure Verified Modules (AVM) Used

All 21 unique AVM modules referenced across the 9 stacks are officially published and maintained by Microsoft on the [Terraform Registry](https://registry.terraform.io/namespaces/Azure):

| Domain | AVM Module |
|---|---|
| Compute / Web | `Azure/avm-res-web-site/azurerm` |
| Compute / Containers | `Azure/avm-res-app-containerapp/azurerm`, `Azure/avm-res-app-managedenvironment/azurerm` |
| Data / SQL | `Azure/avm-res-sql-server/azurerm` |
| Data / PostgreSQL | `Azure/avm-res-dbforpostgresql-flexibleserver/azurerm` |
| Data / Cosmos | `Azure/avm-res-documentdb-databaseaccount/azurerm`, `Azure/avm-res-documentdb-mongocluster/azurerm` |
| Data / Cache | `Azure/avm-res-cache-redis/azurerm` |
| Identity | `Azure/avm-res-managedidentity-userassignedidentity/azurerm` |
| Secrets | `Azure/avm-res-keyvault-vault/azurerm` |
| Storage | `Azure/avm-res-storage-storageaccount/azurerm` |
| Monitoring | `Azure/avm-res-operationalinsights-workspace/azurerm`, `Azure/avm-res-insights-component/azurerm` |
| Backup | `Azure/avm-res-recoveryservices-vault/azurerm` |
| Networking | `Azure/avm-res-network-virtualnetwork/azurerm`, `Azure/avm-res-network-networksecuritygroup/azurerm`, `Azure/avm-res-network-routetable/azurerm`, `Azure/avm-res-network-natgateway/azurerm`, `Azure/avm-res-network-privatednszone/azurerm`, `Azure/avm-res-network-privateendpoint/azurerm` |
| Resource hierarchy | `Azure/avm-res-resources-resourcegroup/azurerm` |

A small number of resources use `azurerm_*` native resources where no GA AVM module exists yet (e.g. App Service Plan, SQL diagnostic settings, automatic tuning workaround). These are clearly marked in each stack’s `manifest.yaml`.

---

## Validation Evidence

All stacks were applied end-to-end on a real Azure MSDN Platforms subscription between **2026-04-24 and 2026-04-28**, with the following totals:

- **9 stacks production-applied** on `francecentral` (8) and `southeastasia` (platform-baseline phase 2)
- **5 stacks with functional smoke tests** verifying passwordless auth, audit pipeline, Defender state, private network reachability, and resource locks via REST API + `az` CLI
- **Cleanup post-validation** verified synchronous: 0 residual resource groups, 0 orphan subscription-level diagnostic settings

Apply counts and smoke results per stack are listed in the catalog table above and in each stack’s `CHANGELOG.md`.

---

## Repository Structure

```
azure-terraform-avm-secure-stacks/
├── README.md                          # This file
├── LICENSE                            # Apache 2.0
├── .gitignore
├── platform-baseline/                 # Shared hub: VNet, LAW, KV, audit storage, policies
├── app-service-postgresql/
├── app-service-sql/
├── app-service-cosmosdb/
├── app-service-mongodb/
├── container-apps-postgresql/
├── container-apps-sql/
├── container-apps-cosmosdb/
└── container-apps-mongodb/
```

Each stack is independent and can be applied standalone. The `platform-baseline` stack is optional — it provides shared infrastructure (centralized Log Analytics, Key Vault, audit storage) that the other stacks can consume in `corp` (brownfield) mode instead of recreating their own.

---

## Requirements

- **Terraform** `>= 1.9`
- **azurerm provider** `~> 4.0`
- **Azure CLI** (for the initial `az login`)
- An Azure subscription with sufficient quotas for the target region
- For passwordless DB admin: an Entra ID group with the human admins as members (created automatically if you provide `db_admin_members`)
- For GitHub Actions deploy: a service principal with federated credentials (see `README-GITHUB-OIDC.md` in any stack)

---

## License

Apache License 2.0 — see [`LICENSE`](./LICENSE). You can use, modify, and redistribute these stacks freely, including in commercial products, as long as you retain the copyright notice and license text.

---

## Disclaimer

This code is provided **“AS IS”**, without warranty of any kind. It must be reviewed and validated by a qualified person (DevOps, Cloud Architect, security team) before deployment to any production environment. **The author is not responsible for any Azure costs, security incidents, data loss, outages, or regulatory non-compliance resulting from deploying this code.** Framework alignment statements (MCSB, CAF, WAF, NIS2, GDPR) describe technical control mapping and are not certifications.

---

## About

These stacks are generated by a private engine that composes the [official Microsoft AVM modules](https://aka.ms/avm) into opinionated, production-ready Azure architectures. The engine itself is not published — only the produced Terraform code is open-source under Apache 2.0.

Built and maintained by [@f-leroy](https://github.com/f-leroy).

---

## Keywords

azure terraform · azure verified modules · avm · azure terraform stacks · passwordless entra · entra id terraform · azure security baseline · mcsb terraform · caf terraform · waf terraform · nis2 azure · gdpr azure · rgpd azure · azure private endpoint · azure key vault terraform · azure sql terraform · postgresql flexible terraform · cosmos db terraform · cosmos mongo vcore terraform · azure app service terraform · azure container apps terraform · production terraform azure · azure 2026
