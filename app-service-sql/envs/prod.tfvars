# ============================================================
# AethronOps — Production Mode
# Generated: 2026-04-27
# ============================================================
#
# Follow sections 1–7 in order. Each section has inline help.
#
# Local review:  terraform plan -var-file=envs/prod.tfvars
# Apply via CI:  push to main → GitHub Actions (see README-GITHUB-OIDC.md)
#
# TODO: Adapt these values to your environment
#   1. Change project_name to your project identifier
#   ⚠ project_name MUST differ from platform-baseline to avoid RG name collision
#   2. Optionally adjust location and tags
#   3. Pick a wiring mode in the WIRING block below (A, B or C)
#   Note: Run 'az account show --query id -o tsv' to get your subscription_id
# ============================================================

# ────────────────────────────────────────────────────────────
# 1. IDENTITY — Who is this stack for?
# ────────────────────────────────────────────────────────────

subscription_id = "00000000-0000-0000-0000-000000000000" # az account show --query id -o tsv
project_name    = "myproject"                            # max 8 chars, lowercase + hyphens only (KV limit = 24 chars)
environment     = "prod"                                 # dev | uat | test | staging | prod
location        = "francecentral"                        # Azure region (az account list-locations -o table)
region_short    = "frc"                                  # Short code for naming (e.g. weu, frc, eus2)

# ────────────────────────────────────────────────────────────
# 2. NAMING — Makes resource names globally unique
# ────────────────────────────────────────────────────────────
# Pattern: {prefix}-[org]-[bu]-{project}-{env}-{region}-[instance]
# Example: kv-acme-fin-myapp-prod-frc-001

org_code        = "" # Organization code 2-8 chars (e.g. "acme", "bnpf")
business_unit   = "" # Department code 2-8 chars (e.g. "fin", "hr", "it")
instance_number = "" # Instance number (e.g. "001") — for multiple deployments

tags = {
  owner   = "team@company.com"
  project = "myproject"
}

# ────────────────────────────────────────────────────────────
# 3. GOVERNANCE — Required tags + security options
# ────────────────────────────────────────────────────────────

cost_center           = "unassigned" # TODO: your cost center (e.g. "IT-1234")
owner                 = "unassigned" # TODO: owner email (e.g. "team@company.com")
data_classification   = "internal"   # public | internal | confidential | restricted
confidentiality_level = "C2"         # C1=public | C2=internal | C3=confidential | C4=restricted
criticality           = "high"       # low | medium | high | critical
operational_hours     = "24x7"       # 24x7 | business-hours | extended | on-demand
backup_policy         = "standard"   # none | basic | standard | premium | immutable

require_private_endpoints = true  # Zero-trust: private endpoints on all PaaS
enable_resource_locks     = false # WARNING: true = locks VNet/KV/RG. App stacks CANNOT deploy on top (subnet delegation + role assignments blocked). Enable ONLY after all workloads are deployed.
policy_enforcement_mode   = false # Audit only — flip true after first deploy for Deny mode

# Subscription-level singletons (set true ONLY if not already configured):
enable_security_contact = false # Security Center Contact (one per subscription)
enable_defender_plans   = false # Defender for Cloud (~€45-50/month for a typical stack). Detects SQL injection, brute force, anomalies.

# ────────────────────────────────────────────────────────────
# 4. TOGGLES & SIZING — Optional components and infrastructure defaults
# ────────────────────────────────────────────────────────────

# ────────────────────────────────────────────────────────────
# TOGGLES — Optional components (set false to skip)
# ────────────────────────────────────────────────────────────

enable_autoscale = true # Auto-scale App Service Plan on CPU

# ────────────────────────────────────────────────────────────
# APP RUNTIME — Choose your application stack
# ────────────────────────────────────────────────────────────

app_runtime         = "python"  # python | node | dotnet | java | php
app_runtime_version = "3.12"    # python: 3.12 | node: 22-lts | dotnet: 8.0 | java: 17 | php: 8.3
health_check_path   = "/health" # Your app health endpoint

# ────────────────────────────────────────────────────────────
# DATABASE AUTH — Entra ID passwordless (Microsoft CAF 2026 Zero Trust baseline)
# ────────────────────────────────────────────────────────────

enable_db_passwordless = true # Entra ID-only auth — no password stored. Apps use Managed Identity tokens.

# db_admin_members: Entra object IDs granted DB admin access (via the auto-created
# db-admins-<project> Entra group). The App Service Managed Identity is added
# automatically; list here the humans/groups/SPs who also need admin access.
#
# Find YOUR Entra object_id :
#   az ad signed-in-user show --query id -o tsv
# Find a group ID :
#   az ad group show --group "DevOps Team" --query id -o tsv
#
db_admin_members = [
  # "11111111-2222-3333-4444-555555555555",  # Your Entra user object_id (replace)
]

# db_admin_group_name = ""  # Optional custom group display name. Default: db-admins-<name_prefix>-<rand4>

# ────────────────────────────────────────────────────────────
# AZURE AUTO-MANAGEMENT — 2026 free features (keep ON unless constraint)
# ────────────────────────────────────────────────────────────

sql_automatic_tuning_enabled = true          # ✅ WIRED (azapi) — CreateIndex + DropIndex + ForceLastGoodPlan in Auto mode
sql_maintenance_window       = "SQL_Default" # Default blocks patches 8am-5pm local. Options: SQL_Default | SQL_FranceCentral_DB_1 (weekday 22h-6h) | SQL_FranceCentral_DB_2 (weekend)

# ── Recommended DB alerts (Azure 2026 catalog) ──
enable_recommended_db_alerts = true # 4-5 alerts per DB: CPU/memory/storage/connections > thresholds
# Requires budget_alert_emails filled in section 7

# ────────────────────────────────────────────────────────────
# SIZING — Override infrastructure defaults
# ────────────────────────────────────────────────────────────

# log_analytics_retention_days = 365   # 30-730 (NIS2: 180+)
# log_analytics_daily_quota_gb = 10    # -1 = unlimited
# key_vault_soft_delete_days   = 90    # 7-90 (MCSB DP-8: 90)
backup_cross_region_restore = false      # true = cross-region DR (DORA Art.11). Not all regions.
backup_immutability         = "Unlocked" # Disabled | Unlocked | Locked (DORA Art.12 = Unlocked minimum)

# ────────────────────────────────────────────────────────────
# 5. NETWORKING — VNet, peering, hub-spoke
# ────────────────────────────────────────────────────────────

# ────────────────────────────────────────────────────────────
# 6. WIRING — Connect to existing Azure infrastructure
# ────────────────────────────────────────────────────────────
#
# IMPORTANT: This production pack does NOT create its own network.
# You need ONE of these BEFORE deploying:
#
#   Option 1: Deploy AethronOps platform-baseline first (recommended)
#             → creates all shared resources automatically
#             → then use Mode A (remote state) or Mode B (IDs) below
#
#   Option 2: Use your own existing Azure resources (Mode B)
#             You need at minimum:
#               - 1 VNet with a subnet delegated to Microsoft.Web/serverFarms
#               - 1 subnet for Private Endpoints (no delegation)
#               - 1 NAT Gateway associated to the app subnet
#               - 1 NSG on each subnet
#
#   Minimum Azure CLI commands to create them manually:
#     az group create -n rg-platform -l francecentral
#     az network vnet create -g rg-platform -n vnet-prod --address-prefix 10.0.0.0/16
#     az network vnet subnet create -g rg-platform --vnet-name vnet-prod -n snet-app \
#       --address-prefixes 10.0.1.0/24 --delegations Microsoft.Web/serverFarms
#     az network vnet subnet create -g rg-platform --vnet-name vnet-prod -n snet-pe \
#       --address-prefixes 10.0.3.0/24
#

# ────────────────────────────────────────────────────────────
# WIRING — Connect this stack to your existing Azure infrastructure
# ────────────────────────────────────────────────────────────
#
# Pick ONE of the deployment modes below for the SHARED VNet (REQUIRED).
# In production tier, the VNet is shared from your platform — AethronOps
# does NOT create it locally. Leaving all VNet vars empty FAILS at plan
# time with a clear precondition error.
#
#   MODE A  Remote state lookup (AethronOps platform-baseline already deployed)
#   MODE B  Explicit Azure Resource IDs            ← RECOMMENDED for existing infra
#   MODE C  Name + Resource Group fallback         ← legacy / convention-based
#
# These modes can be mixed at the resource level: you can force a VNet
# via existing_vnet_id (Mode B) and let everything else auto-discover
# via remote state (Mode A). Explicit IDs always win over data source lookups.
#
# ────────────────────────────────────────────────────────────

# ─── MODE A · Remote state (uncomment if using platform-baseline) ───
# platform_state_rg  = "rg-myproject-prod-frc"
# platform_state_sa  = "stmyprojectprod"
# platform_state_key = "platform.tfstate"

# ─── MODE B · Explicit Azure Resource IDs (RECOMMENDED) ─────────────
# Paste the Azure Resource ID of each shared resource you already own.
# Get the ID with:  az resource show --ids <name> --query id -o tsv
# Or in the portal: 'JSON View' on any resource → 'id' field.

existing_vnet_id                   = "" # /subscriptions/.../virtualNetworks/vnet-...
existing_subnet_app_name           = "" # subnet for the app (e.g. "snet-app-001", delegated to Microsoft.Web/serverFarms)
existing_subnet_pe_name            = "" # subnet for Private Endpoints (e.g. "snet-pe", no delegation)
existing_nat_gateway_id            = "" # /subscriptions/.../natGateways/ng-...
existing_network_security_group_id = "" # /subscriptions/.../networkSecurityGroups/nsg-...
existing_redis_cache_id            = "" # /subscriptions/.../Redis/redis-...
existing_private_endpoint_redis_id = "" # /subscriptions/.../privateEndpoints/pe-redis-...

# Private DNS Zones — required when using private endpoints with
# centralised DNS hosting (typical hub-spoke topology). Leave empty
# to let this stack create the zones in its own resource group.
existing_private_dns_zone_kv_id      = "" # /subscriptions/.../privateDnsZones/privatelink.vaultcore.azure.net
existing_private_dns_zone_storage_id = "" # /subscriptions/.../privateDnsZones/privatelink.blob.core.windows.net
existing_private_dns_zone_sql_id     = "" # /subscriptions/.../privateDnsZones/privatelink.database.windows.net
existing_private_dns_zone_redis_id   = "" # /subscriptions/.../privateDnsZones/privatelink.redis.cache.windows.net

# ─── MODE C · Name + RG fallback (legacy) ───────────────────────────
# Enable this only if you cannot obtain Azure Resource IDs but know
# the resource names. Each *_name pair below is looked up via data
# source against the matching *_rg. The lookup FAILS LOUDLY at plan
# time if any resource is missing — that's intentional, it forces
# you to fix the wiring before any apply.

brownfield_lookup = false # set to true to activate the name+rg lookups below

# existing_nat_gateway_name              = ""
# existing_nat_gateway_rg                = ""
# existing_network_security_group_name   = ""
# existing_network_security_group_rg     = ""
# existing_redis_cache_name              = ""
# existing_redis_cache_rg                = ""
# existing_private_endpoint_redis_name   = ""
# existing_private_endpoint_redis_rg     = ""

# ────────────────────────────────────────────────────────────
# EXISTING INFRASTRUCTURE — Shared resources from platform-baseline
# These are auto-filled by Mode A (remote state). Only fill manually
# if using Mode B and want to override specific resources.
# ────────────────────────────────────────────────────────────

existing_resource_group_name = "" # e.g. "rg-platform-prod-weu"
existing_log_analytics_id    = "" # e.g. "/subscriptions/.../resourceGroups/.../providers/Microsoft.OperationalInsights/workspaces/log-..."
existing_key_vault_id        = "" # e.g. "/subscriptions/.../resourceGroups/.../providers/Microsoft.KeyVault/vaults/kv-..."

# ────────────────────────────────────────────────────────────
# 7. FINOPS — Budget alerts and cost optimization
# ────────────────────────────────────────────────────────────

enable_finops              = true
monthly_budget_eur         = 1000
budget_alert_emails        = ["finops@company.com"] # TODO: Change to your team email
finops_webhook_url         = ""                     # Optional: Teams/Slack webhook for alerts
log_retention_days         = 365
enable_storage_lifecycle   = false # Azure auto-creates managementPolicies/default — enable after first apply
storage_cool_after_days    = 60
storage_archive_after_days = 180
enable_vm_schedule         = false # No VMs in this stack
enable_paas_schedule       = false # PROD: no auto stop (App Service/DB 24/7). Set true only if dev-like low-traffic prod.
schedule_timezone          = "Europe/Paris"
