# platform-baseline — Production

<!-- Badges -->
![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.9-844FBA?logo=terraform&logoColor=white)
![AVM](https://img.shields.io/badge/Azure%20Verified%20Modules-26%20modules-0078D4?logo=microsoftazure&logoColor=white)
![Resources](https://img.shields.io/badge/Terraform%20Resources-82-844FBA)
![Tier](https://img.shields.io/badge/Tier-production-green)
![Frameworks](https://img.shields.io/badge/Frameworks-CAF%20%7C%20DOCS%20%7C%20GITHUB%20%7C%20MCSB%20%7C%20NIS2%20%7C%20PRICING%20%7C%20REGISTRY%20%7C%20RGPD%20%7C%20WAF-success)
![Mode](https://img.shields.io/badge/Mode-standalone-lightgrey)

> **Cost & Performance** — ~€150-300/month, deploys in 12-15 minutes, 82 Terraform resources.

> **AethronOps** — Azure infrastructure aligned with security best practices.
> All resources use [Azure Verified Modules (AVM)](https://aka.ms/avm), officially maintained by Microsoft.

> [!WARNING]
> **This code is provided "AS IS".** It must be reviewed and validated by a qualified person
> (DevOps, Cloud Architect, security team) before any deployment. Never deploy to production
> without testing in dev/uat first. **AethronOps is not responsible for any Azure costs,
> security incidents, data loss, outages, or regulatory non-compliance resulting from
> deploying this code.** See the Disclaimer section below.

> **Deployment Mode: Standalone**
>
> This stack is self-contained. All required resources (networking, monitoring, security, identity)
> are created within this deployment. No external prerequisites — deploy it in any Resource Group
> on any Azure subscription and it will work independently.
>
> For enterprise environments with centralized governance (Hub-Spoke, shared Log Analytics,
> central Key Vault), switch to **corp** mode to consume these resources via brownfield
> instead of recreating them.

---

## Usage

```bash
# Follow sections 1-7 in envs/prod.tfvars
terraform init
terraform plan -var-file=envs/prod.tfvars
# Deploy via CI/CD — see INSTALL.md
```

**Full installation guide:** [INSTALL.md](./INSTALL.md)


## Architecture

| | |
|---|---|
| **Pattern** | `platform-baseline` |
| **Tier** | production (Production) |
| **AVM Modules** | 26 Azure Verified Modules |
| **Terraform Resources** | 82 resources deployed |
| **Region** | `francecentral` |

---

## Components

<details open>
<summary><strong>What each resource does and how it is secured</strong> (26 modules, 82 resources)</summary>

| Resource | Purpose | Security |
|:---------|:--------|:---------|
| **Resource Group** | Logical container for all resources — enables unified RBAC, tagging, billing, and lifecycle management. | CAF naming convention, tag inheritance, RBAC scoping |
| **Log Analytics** | Central logging and monitoring — all services send diagnostic logs here. | 30-day retention, query-based alerts, SIEM-ready export (MCSB LT-1/LT-5) |
| **Managed Identity** | Passwordless authentication for all services — no credentials to manage or rotate. | User-assigned identity, RBAC least-privilege, no shared keys (MCSB IM-1) |
| **Key Vault** | Centralized secrets, keys, and certificates management. | RBAC authorization, soft-delete enabled, purge protection, network ACLs (MCSB DP-1/DP-3) |
| **Backup Vault** | Automated backup and disaster recovery (premium only). | Cross-region replication, immutable vaults, retention policies |
| **Virtual Network** | Isolated network for all services — subnets separate tiers (app, data, security). | NSG per subnet, no public IPs by default, DDoS protection in premium |
| **NAT Gateway** | Shared outbound gateway — fixed public IP for all subnets, no default internet egress. | Static IP for firewall allowlisting, zone-redundant, SNAT port management (MCSB NS-1) |
| **Network Security Group (app)** | Firewall rules per subnet — controls inbound/outbound traffic. | Deny-all default, explicit allow rules only, logged to Log Analytics |
| **Network Security Group (pe)** | Firewall rules per subnet — controls inbound/outbound traffic. | Deny-all default, explicit allow rules only, logged to Log Analytics |
| **Network Security Group (data)** | Firewall rules per subnet — controls inbound/outbound traffic. | Deny-all default, explicit allow rules only, logged to Log Analytics |
| **Route Table** | User-defined routes (UDR) — forces traffic through firewall or controlled egress path. | BGP propagation disabled, default route to Internet or Firewall (MCSB NS-3) |
| **Private DNS Zone (kv)** | Custom DNS resolution for private endpoints — routes traffic through VNet. | Linked to VNet, auto-registration, supports split-horizon DNS |
| **Private DNS Zone (blob)** | Custom DNS resolution for private endpoints — routes traffic through VNet. | Linked to VNet, auto-registration, supports split-horizon DNS |
| **Private DNS Zone (psql)** | Custom DNS resolution for private endpoints — routes traffic through VNet. | Linked to VNet, auto-registration, supports split-horizon DNS |
| **Private DNS Zone (redis)** | Custom DNS resolution for private endpoints — routes traffic through VNet. | Linked to VNet, auto-registration, supports split-horizon DNS |
| **Redis Cache** | In-memory cache and message broker — low-latency data access. | TLS configured, VNet integration in premium, access keys + RBAC (MCSB DP-1) |
| **Private Endpoint (kv)** | Private network connection to PaaS services — no public internet exposure. | DNS integration, NSG support, service-specific access (MCSB NS-3) |
| **Private Endpoint (redis)** | Private network connection to PaaS services — no public internet exposure. | DNS integration, NSG support, service-specific access (MCSB NS-3) |
| **Private DNS Zone (mysql)** | Custom DNS resolution for private endpoints — routes traffic through VNet. | Linked to VNet, auto-registration, supports split-horizon DNS |
| **Private DNS Zone (sql)** | Custom DNS resolution for private endpoints — routes traffic through VNet. | Linked to VNet, auto-registration, supports split-horizon DNS |
| **Private DNS Zone (cosmos)** | Custom DNS resolution for private endpoints — routes traffic through VNet. | Linked to VNet, auto-registration, supports split-horizon DNS |
| **Private DNS Zone (acr)** | Custom DNS resolution for private endpoints — routes traffic through VNet. | Linked to VNet, auto-registration, supports split-horizon DNS |
| **Private DNS Zone (mongo)** | Custom DNS resolution for private endpoints — routes traffic through VNet. | Linked to VNet, auto-registration, supports split-horizon DNS |
| **Security Contact** | Subscription-level alert recipient for Microsoft Defender for Cloud. | Email notifications for security incidents (MCSB IR-2) |
| **Defender for Cloud** | Threat detection across Azure services — anomaly detection, vulnerability scanning. | CloudPosture, KeyVaults, Storage, ARM, DNS, AppServices, Containers (MCSB LT-1) |
| **Subscription Diagnostic** | Activity Log export to Log Analytics — audit trail for all subscription-level operations. | Administrative, Security, ServiceHealth, Policy events (MCSB LT-3) |

</details>

---

## Enterprise Customization

<details>
<summary><strong>Extend this stack with your organization's policies</strong></summary>

| Customization | How |
|:--------------|:----|
| **Custom tags** | Add mandatory tags in `custom_tags` variable (cost center, business unit...) |
| **Network policies** | Set `require_private_endpoints = true` for zero-trust networking |
| **VNet capacity** | Each full stack creates 2-4 Private Endpoints. Azure limit is 1,000 PE per VNet |
| **Checkov policies** | Add your rules in `.checkov.yaml` or `custom_checks/` directory |
| **Azure Policy** | Add assignments in a `custom_policies.tf` file (not overwritten by AethronOps) |

See `SECURITY-POSTURE.md` for the full security controls mapping with space for your enterprise requirements.

</details>

---

## FinOps — Cost Optimization Settings

<details>
<summary><strong>How to enable, disable, or customize each FinOps feature</strong></summary>

All FinOps resources are in `finops.tf`. Each feature has a dedicated toggle variable.

### Global On/Off

| Variable | Default | Effect |
|:---------|:--------|:-------|
| `enable_finops` | `true` | Master switch — disables ALL FinOps resources when `false` |

### Budget Alerts

| Variable | Default | Effect |
|:---------|:--------|:-------|
| `monthly_budget_eur` | `50`/`200`/`1000` (dev/uat/prod) | Monthly budget threshold in EUR |
| `budget_alert_emails` | `[]` | Email recipients (alerts fire at 50%, 80%, 100%, 120%) |
| `finops_webhook_url` | `""` | Optional Teams/Slack webhook for alerts |

To disable budget alerts: set `budget_alert_emails = []`.

### Removing FinOps Entirely

If you don't want any FinOps resources:

```hcl
# In envs/<env>.tfvars:
enable_finops = false
```

This sets `count = 0` on all FinOps resources. No Automation Account, no budget alerts, no lifecycle policies.
You can also safely delete the `finops.tf` file entirely — no other file depends on it.

</details>


## Integrating into an Existing Project

<details>
<summary><strong>Option A — Use this stack as-is</strong> (recommended)</summary>

Deploy this stack as a separate Terraform workspace. It creates its own Resource Group, VNet, and supporting services. Your existing infrastructure is not affected.

</details>

<details>
<summary><strong>Option B — Cherry-pick specific files</strong></summary>

Each `.tf` file is independent. Copy the files you need into your project and adapt the references:
- Replace `module.resource_group.name` with your own resource group name
- Replace `module.key_vault.resource_id` with your own Key Vault ID
- Replace `module.log_analytics.resource.id` with your own Log Analytics workspace ID

> [!NOTE]
> If you rewrite AVM modules as native `azurerm` resources, you are responsible for implementing the equivalent security configuration. AethronOps validates only the AVM-based code provided in this stack. See the Sources section below for the exact modules used.

</details>

<details>
<summary><strong>Brownfield — Use existing infrastructure</strong></summary>

If you already have a VNet, Key Vault, or Log Analytics workspace, reference them instead of creating new ones:

```hcl
# Example: use an existing VNet (in networking.tf)
data "azurerm_virtual_network" "existing" {
  name                = "vnet-enterprise-prod-weu"
  resource_group_name = "rg-network-prod-weu"
}
# Then reference: data.azurerm_virtual_network.existing.id
```

| Replace this module | With this data source |
|:--------------------|:----------------------|
| `module "virtual_network"` | `data "azurerm_virtual_network"` |
| `module "key_vault"` | `data "azurerm_key_vault"` |
| `module "log_analytics"` | `data "azurerm_log_analytics_workspace"` |
| `module "resource_group"` | `data "azurerm_resource_group"` |

</details>

---

## File Structure

| File | Purpose |
|:-----|:--------|
| `main.tf` | Terraform config, providers, locals |
| `resource_group.tf` | Resource group (CAF naming) |
| `*.tf` (domain files) | One file per functional domain |
| `variables.tf` | Input variables with validation |
| `outputs.tf` | Useful outputs (IDs, endpoints) |
| `envs/<env>.tfvars` | Selected tier variable values |
| `SECURITY-POSTURE.md` | Security controls mapping (audit preparation aid) |
| `.checkov.yaml` | Security scan configuration |

---

## Security

> [!IMPORTANT]
> All modules are [Azure Verified Modules](https://aka.ms/avm) — officially maintained by Microsoft.
> Security framework references (CAF, MCSB, GDPR, NIS2) are documented in each `.tf` file header as an audit preparation aid.
> See `SECURITY-POSTURE.md` for the detailed security controls mapping.

---

## Sources

> All modules are [Azure Verified Modules (AVM)](https://aka.ms/avm), maintained by Microsoft. Versions pinned at generation time.

| Component | Module | Version | Link |
|:----------|:-------|:--------|:-----|
| resource-group | `Azure/avm-res-resources-resourcegroup/azurerm` | `~> 0.2` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-resources-resourcegroup/azurerm) |
| log-analytics | `Azure/avm-res-operationalinsights-workspace/azurerm` | `~> 0.4` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-operationalinsights-workspace/azurerm) |
| managed-identity | `Azure/avm-res-managedidentity-userassignedidentity/azurerm` | `~> 0.3` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-managedidentity-userassignedidentity/azurerm) |
| key-vault | `Azure/avm-res-keyvault-vault/azurerm` | `~> 0.10` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-keyvault-vault/azurerm) |
| backup-vault | `Azure/avm-res-recoveryservices-vault/azurerm` | `0.3.2` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-recoveryservices-vault/azurerm) |
| virtual-network | `Azure/avm-res-network-virtualnetwork/azurerm` | `0.17.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-virtualnetwork/azurerm) |
| nat-gateway | `Azure/avm-res-network-natgateway/azurerm` | `~> 0.3` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-natgateway/azurerm) |
| network-security-group-app | `Azure/avm-res-network-networksecuritygroup/azurerm` | `0.5.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-networksecuritygroup/azurerm) |
| network-security-group-pe | `Azure/avm-res-network-networksecuritygroup/azurerm` | `0.5.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-networksecuritygroup/azurerm) |
| network-security-group-data | `Azure/avm-res-network-networksecuritygroup/azurerm` | `0.5.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-networksecuritygroup/azurerm) |
| route-table | `Azure/avm-res-network-routetable/azurerm` | `~> 0.3` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-routetable/azurerm) |
| private-dns-zone-kv | `Azure/avm-res-network-privatednszone/azurerm` | `~> 0.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-privatednszone/azurerm) |
| private-dns-zone-blob | `Azure/avm-res-network-privatednszone/azurerm` | `~> 0.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-privatednszone/azurerm) |
| private-dns-zone-psql | `Azure/avm-res-network-privatednszone/azurerm` | `~> 0.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-privatednszone/azurerm) |
| private-dns-zone-redis | `Azure/avm-res-network-privatednszone/azurerm` | `~> 0.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-privatednszone/azurerm) |
| redis-cache | `Azure/avm-res-cache-redis/azurerm` | `~> 0.4` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-cache-redis/azurerm) |
| private-endpoint-kv | `Azure/avm-res-network-privateendpoint/azurerm` | `0.2.0` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-privateendpoint/azurerm) |
| private-endpoint-redis | `Azure/avm-res-network-privateendpoint/azurerm` | `0.2.0` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-privateendpoint/azurerm) |
| private-dns-zone-mysql | `Azure/avm-res-network-privatednszone/azurerm` | `~> 0.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-privatednszone/azurerm) |
| private-dns-zone-sql | `Azure/avm-res-network-privatednszone/azurerm` | `~> 0.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-privatednszone/azurerm) |
| private-dns-zone-cosmos | `Azure/avm-res-network-privatednszone/azurerm` | `~> 0.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-privatednszone/azurerm) |
| private-dns-zone-acr | `Azure/avm-res-network-privatednszone/azurerm` | `~> 0.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-privatednszone/azurerm) |
| private-dns-zone-mongo | `Azure/avm-res-network-privatednszone/azurerm` | `~> 0.1` | [Registry](https://registry.terraform.io/modules/Azure/avm-res-network-privatednszone/azurerm) |
| security-contact | `` (native) | azurerm ~> 4.0 | [Provider docs](https://registry.terraform.io/providers/hashicorp/azurerm/latest) |
| defender-plans | `` (native) | azurerm ~> 4.0 | [Provider docs](https://registry.terraform.io/providers/hashicorp/azurerm/latest) |
| subscription-diagnostic | `` (native) | azurerm ~> 4.0 | [Provider docs](https://registry.terraform.io/providers/hashicorp/azurerm/latest) |

| Provider | Version | Purpose |
|:---------|:--------|:--------|
| `hashicorp/azurerm` | `~> 4.0` | Azure Resource Manager |
| `Azure/azapi` | `~> 2.4` | Azure API (advanced resources) |
| `hashicorp/random` | `~> 3.6` | Random strings (storage naming) |

---

## Disclaimer

This Terraform code is provided **"AS IS"** without warranty of any kind. AethronOps provides
technical foundations **aligned with** security frameworks (MCSB, CAF, RGPD, NIS2...) but
**does not certify, attest, or guarantee compliance**. Regulatory compliance requires formal
audits by accredited assessors.

- AethronOps **does not access** your Azure environment, your repo, or your credentials.
- **No warranty** — you are solely responsible for deployment and Azure costs.
- **Mandatory review** — review all `.tf` files and `envs/<env>.tfvars` before deploying.
- **No legal advice** — consult qualified legal counsel for regulatory matters.


---

<p align="center">
<sub>Generated by <strong>AethronOps v3</strong> — 26 modules AVM, 82 Terraform resources, production tier</sub>
</p>
