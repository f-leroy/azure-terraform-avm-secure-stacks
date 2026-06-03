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
#   2. Optionally adjust location and tags
#   3. Optionally fill EXISTING INFRASTRUCTURE to plug into existing resources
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

enable_shared_redis = true # Shared Redis Cache (~$14-140/month)
enable_nat_gateway  = true # NAT Gateway for fixed outbound IP (~$30/month)

# ────────────────────────────────────────────────────────────
# SIZING — Override infrastructure defaults
# ────────────────────────────────────────────────────────────

# log_analytics_retention_days = 365   # 30-730 (NIS2: 180+)
# log_analytics_daily_quota_gb = 10    # -1 = unlimited
# key_vault_soft_delete_days   = 90    # 7-90 (MCSB DP-8: 90)
backup_cross_region_restore = false      # true = cross-region DR (DORA Art.11). Not all regions.
backup_immutability         = "Unlocked" # Disabled | Unlocked | Locked (DORA Art.12 = Unlocked minimum)
# nat_gateway_idle_timeout      = 10   # 4-120 minutes
# redis_sku_name    = "Standard"       # Basic | Standard | Premium
# redis_capacity    = 1                # 0-6 (Basic/Standard), 1-5 (Premium)

# ────────────────────────────────────────────────────────────
# 5. NETWORKING — VNet, peering, hub-spoke
# ────────────────────────────────────────────────────────────

# ────────────────────────────────────────────────────────────
# NETWORKING — VNet address space
# Hub = 10.0.0.0/16, dev = 10.1.0.0/16, uat = 10.2.0.0/16, prod = 10.3.0.0/16
# ────────────────────────────────────────────────────────────

vnet_address_space = "10.3.0.0/16"

# ────────────────────────────────────────────────────────────
# HUB-SPOKE PEERING — Connect to hub VNet
#
# ⚠ WARNING — MODIFIES EXISTING NETWORK:
#   - Peering creates a resource in the Hub RG (hub_to_spoke)
#   - SP/OIDC must have 'Network Contributor' on the Hub RG
#   - Spoke CIDR must NOT overlap with hub or other spokes
#   - terraform destroy will remove the peering (prevent_destroy enabled)
#   - Test in dev BEFORE applying to prod
#
# Leave hub_vnet_id empty to disable peering.
# All 3 variables must be ALL set or ALL empty.
# ────────────────────────────────────────────────────────────

hub_vnet_id             = "" # /subscriptions/.../virtualNetworks/vnet-hub-prod-frc
hub_vnet_name           = "" # vnet-hub-prod-frc
hub_resource_group_name = "" # rg-hub-prod-frc
# hub_firewall_private_ip not used in this tier (no route-table + VM or not standard/premium)

# ────────────────────────────────────────────────────────────
# 6. WIRING — Connect to existing Azure infrastructure
# ────────────────────────────────────────────────────────────
#
# ────────────────────────────────────────────────────────────
# EXISTING INFRASTRUCTURE (optional — leave empty to create new)
# Fill to reuse existing Azure resources instead of creating new ones.
# Default empty string = create new resource.
# ────────────────────────────────────────────────────────────

existing_resource_group_name = "" # e.g. "rg-platform-prod-weu"
existing_log_analytics_id    = "" # e.g. "/subscriptions/.../resourceGroups/.../providers/Microsoft.OperationalInsights/workspaces/log-..."
existing_key_vault_id        = "" # e.g. "/subscriptions/.../resourceGroups/.../providers/Microsoft.KeyVault/vaults/kv-..."
existing_vnet_id             = "" # e.g. "/subscriptions/.../resourceGroups/.../providers/Microsoft.Network/virtualNetworks/vnet-..."
existing_subnet_app_name     = "" # e.g. "snet-app"
existing_subnet_pe_name      = "" # e.g. "snet-pe"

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
