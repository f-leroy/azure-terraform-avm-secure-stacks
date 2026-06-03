# ============================================================
# AETHRONOPS v3 — WIRING
# Pattern  : platform-baseline / production
# Tier     : production
# ============================================================
# Auto-generated connections between bricks.
# Key Vault secrets, role assignments, diagnostic settings.
# ============================================================

# ──────────────────────────────────────────────────────────
# RBAC: Managed Identity → Key Vault (Secrets User)
# AVM Key Vault defaults to RBAC mode — access policies
# are NOT supported. Uses role assignment instead.
# ──────────────────────────────────────────────────────────
resource "azurerm_role_assignment" "mi_keyvault_secrets" {
  scope                = local.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = module.managed_identity.principal_id
  principal_type       = "ServicePrincipal"
  lifecycle { ignore_changes = [principal_type] }
}

# ──────────────────────────────────────────────────────────
# RBAC: App Service System Identity → Key Vault (Secrets User)
# Required for @Microsoft.KeyVault() references in app settings.
# ──────────────────────────────────────────────────────────

# ──────────────────────────────────────────────────────────
# Role assignment: Managed Identity → Redis Cache
# ──────────────────────────────────────────────────────────
resource "azurerm_role_assignment" "mi_redis" {
  count                = var.enable_shared_redis ? 1 : 0
  scope                = module.redis_cache[0].resource_id
  role_definition_name = "Redis Cache Contributor"
  principal_id         = module.managed_identity.principal_id
  principal_type       = "ServicePrincipal"
  lifecycle { ignore_changes = [principal_type] }
}

# ──────────────────────────────────────────────────────────
# Redis connection string stored in Key Vault
# ──────────────────────────────────────────────────────────
resource "azurerm_key_vault_secret" "redis_connection_string" {
  count           = var.enable_shared_redis ? 1 : 0
  name            = "${var.project_name}-redis-connection-string"
  value           = module.redis_cache[0].resource.primary_connection_string
  key_vault_id    = local.key_vault_id
  content_type    = "text/plain"
  expiration_date = timeadd(timestamp(), "8760h")

  depends_on = [module.key_vault, azurerm_role_assignment.mi_keyvault_secrets]

  lifecycle { ignore_changes = [expiration_date] }
}

# ──────────────────────────────────────────────────────────
# NAT Gateway: Public IP + Subnet Association
# Azure March 2026: new VNets have no default outbound internet.
# NAT Gateway provides controlled, auditable outbound connectivity.
# MCSB NS-1: network segmentation — outbound via fixed IP
#
# LIMITATIONS (Azure platform):
#   - DDoS Protection: Public IPs associated to NAT Gateway CANNOT
#     have DDoS Protection Standard. Use VNet-level DDoS Plan instead.
#   - Diagnostic settings: NAT Gateway metrics export via diagnostic
#     settings is NOT supported by Azure. Monitor via Azure Monitor
#     metrics (Bytes/Packets/SNAT Connection Count) directly.
#   Ref: https://learn.microsoft.com/azure/nat-gateway/nat-gateway-resource
# ──────────────────────────────────────────────────────────

# Public IP for NAT Gateway — static, zone-redundant (Standard SKU)
resource "azurerm_public_ip" "nat_pip" {
  count               = var.enable_nat_gateway ? 1 : 0
  name                = "pip-ng-${local.name_prefix}"
  resource_group_name = local.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]

  tags = local.common_tags
}

# Associate Public IP to NAT Gateway
resource "azurerm_nat_gateway_public_ip_association" "nat_pip" {
  count                = var.enable_nat_gateway ? 1 : 0
  nat_gateway_id       = module.nat_gateway[0].resource_id
  public_ip_address_id = azurerm_public_ip.nat_pip[0].id
}

# Associate NAT Gateway to subnet snet-app-001
resource "azurerm_subnet_nat_gateway_association" "snet_app_001" {
  count          = var.enable_nat_gateway ? 1 : 0
  subnet_id      = module.virtual_network[0].subnets["snet-app-001"].resource_id
  nat_gateway_id = module.nat_gateway[0].resource_id

  depends_on = [azurerm_nat_gateway_public_ip_association.nat_pip]
}

# Associate NAT Gateway to subnet snet-container-apps
resource "azurerm_subnet_nat_gateway_association" "snet_container_apps" {
  count          = var.enable_nat_gateway ? 1 : 0
  subnet_id      = module.virtual_network[0].subnets["snet-container-apps"].resource_id
  nat_gateway_id = module.nat_gateway[0].resource_id

  depends_on = [azurerm_nat_gateway_public_ip_association.nat_pip]
}

# Associate NAT Gateway to subnet snet-data
resource "azurerm_subnet_nat_gateway_association" "snet_data" {
  count          = var.enable_nat_gateway ? 1 : 0
  subnet_id      = module.virtual_network[0].subnets["snet-data"].resource_id
  nat_gateway_id = module.nat_gateway[0].resource_id

  depends_on = [azurerm_nat_gateway_public_ip_association.nat_pip]
}

# ──────────────────────────────────────────────────────────
# VNet Peering — Hub-Spoke bidirectionnel (MCSB NS-1)
# Conditional: enabled only when hub_vnet_id is set.
#
# NETWORK PROTECTIONS:
#   - Azure management lock CanNotDelete on VNet and RG (governance.tf)
#   - data source validates Hub VNet exists BEFORE creating peering
#   - precondition validates consistency of the 3 hub variables (variables.tf)
#   - depends_on enforces creation order
# ──────────────────────────────────────────────────────────

# Hub VNet lookup — ensures the target exists before peering
data "azurerm_virtual_network" "hub" {
  count = var.hub_vnet_id != "" ? 1 : 0

  name                = var.hub_vnet_name
  resource_group_name = var.hub_resource_group_name
}

# Spoke -> Hub peering
resource "azurerm_virtual_network_peering" "spoke_to_hub" {
  count = var.hub_vnet_id != "" ? 1 : 0

  name                      = "peer-${var.project_name}-${var.environment}-to-hub"
  resource_group_name       = local.resource_group_name
  virtual_network_name      = module.virtual_network[0].name
  remote_virtual_network_id = var.hub_vnet_id

  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
  allow_gateway_transit        = false
  use_remote_gateways          = false

  # CanNotDelete lock on VNet (governance.tf) prevents accidental removal.
  # Peering can be recreated in seconds if needed.

  depends_on = [data.azurerm_virtual_network.hub]
}

# Hub -> Spoke peering (created in Hub RG)
# NOTE: requires Network Contributor rights on the Hub resource group
resource "azurerm_virtual_network_peering" "hub_to_spoke" {
  count = var.hub_vnet_id != "" ? 1 : 0

  name                      = "peer-hub-to-${var.project_name}-${var.environment}"
  resource_group_name       = var.hub_resource_group_name
  virtual_network_name      = var.hub_vnet_name
  remote_virtual_network_id = module.virtual_network[0].resource_id

  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
  allow_gateway_transit        = true
  use_remote_gateways          = false

  # CanNotDelete lock on Hub VNet prevents deletion of the hub VNet
  # (which would break all peerings in the hub-spoke topology).

  depends_on = [azurerm_virtual_network_peering.spoke_to_hub]
}


# ══════════════════════════════════════════════════════════
# DIAGNOSTIC SETTINGS — Centralized logging (MCSB LT-3/LT-5/LT-6)
# All resource logs → Log Analytics Workspace
# NIS2 Art.21(2)(b), DORA Art.13, ISO 27001 A.8.15
# ══════════════════════════════════════════════════════════

resource "azurerm_monitor_diagnostic_setting" "diag_log_analytics" {
  count                      = var.existing_log_analytics_id == "" ? 1 : 0
  name                       = trimsuffix(substr("diag-log-analytics-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = local.log_analytics_id
  log_analytics_workspace_id = local.log_analytics_id

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "diag_virtual_network" {
  count                      = var.existing_vnet_id == "" ? 1 : 0
  name                       = trimsuffix(substr("diag-virtual-network-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = module.virtual_network[0].resource_id
  log_analytics_workspace_id = local.log_analytics_id

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "diag_nat_gateway" {
  count                      = var.existing_nat_gateway_id == "" && var.enable_nat_gateway ? 1 : 0
  name                       = trimsuffix(substr("diag-nat-gateway-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = module.nat_gateway[0].resource_id
  log_analytics_workspace_id = local.log_analytics_id

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "diag_network_security_group_app" {
  count                      = var.existing_network_security_group_id == "" ? 1 : 0
  name                       = trimsuffix(substr("diag-network-security-group-app-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = module.network_security_group_app.resource_id
  log_analytics_workspace_id = local.log_analytics_id

  enabled_log {
    category = "NetworkSecurityGroupEvent"
  }

  enabled_log {
    category = "NetworkSecurityGroupRuleCounter"
  }
}

resource "azurerm_monitor_diagnostic_setting" "diag_network_security_group_pe" {
  count                      = var.existing_network_security_group_id == "" ? 1 : 0
  name                       = trimsuffix(substr("diag-network-security-group-pe-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = module.network_security_group_pe.resource_id
  log_analytics_workspace_id = local.log_analytics_id

  enabled_log {
    category = "NetworkSecurityGroupEvent"
  }

  enabled_log {
    category = "NetworkSecurityGroupRuleCounter"
  }
}

resource "azurerm_monitor_diagnostic_setting" "diag_network_security_group_data" {
  count                      = var.existing_network_security_group_id == "" ? 1 : 0
  name                       = trimsuffix(substr("diag-network-security-group-data-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = module.network_security_group_data.resource_id
  log_analytics_workspace_id = local.log_analytics_id

  enabled_log {
    category = "NetworkSecurityGroupEvent"
  }

  enabled_log {
    category = "NetworkSecurityGroupRuleCounter"
  }
}

resource "azurerm_monitor_diagnostic_setting" "diag_redis_cache" {
  count                      = var.existing_redis_cache_id == "" && var.enable_shared_redis ? 1 : 0
  name                       = trimsuffix(substr("diag-redis-cache-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = module.redis_cache[0].resource_id
  log_analytics_workspace_id = local.log_analytics_id

  enabled_log {
    category_group = "allLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}


# ══════════════════════════════════════════════════════════
# KEY VAULT SECRET EXPIRY ALERTS — MCSB DP-6/DP-7
# Notify 30 days before secret expiration
# ISO 27001 A.8.24, CIS Azure 8.4
# ══════════════════════════════════════════════════════════

# Event Grid subscription for Key Vault secret near-expiry events
# Mode B: Azure allows only ONE system topic per source (KV). Baseline's
# pack already created one — app packs must skip when KV is shared.
resource "azurerm_eventgrid_system_topic" "kv_events" {
  count                  = var.existing_key_vault_id == "" ? 1 : 0
  name                   = trimsuffix(substr("evgt-kv-${local.name_prefix}", 0, 50), "-")
  resource_group_name    = local.resource_group_name
  location               = var.location
  source_arm_resource_id = local.key_vault_id
  topic_type             = "Microsoft.KeyVault.vaults"

  # Azure Event Grid System Topics have a 15-tag limit.
  tags = {
    environment = var.environment
    project     = var.project_name
    managed_by  = "terraform"
    iac_source  = var.iac_source
  }
}

# Event Grid event subscription is NOT created automatically.
# The system topic above captures KV events. To route them:
#   Option 1: Add a Logic App with HTTP trigger
#   Option 2: Use azurerm_eventgrid_system_topic_event_subscription
# The KQL alert below provides secret expiry monitoring without a webhook.

# Metric alert: secrets approaching expiration (MCSB DP-7)
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "secret_expiry_warning" {
  count = var.enable_finops && length(var.budget_alert_emails) > 0 ? 1 : 0

  name                = "alert-secret-expiry-${local.name_prefix}"
  resource_group_name = local.resource_group_name
  location            = var.location
  description         = "Key Vault secrets expiring within ${var.kv_notify_days_before_expiry} days — rotate immediately (MCSB DP-7)"
  severity            = 2 # Warning
  enabled             = true

  scopes                = [local.log_analytics_id]
  evaluation_frequency  = "PT6H"
  window_duration       = "PT6H"
  skip_query_validation = true # BUG-024: AzureDiagnostics columns only exist after first KV events

  criteria {
    query = <<-KQL
      AzureDiagnostics
      | where ResourceProvider == "MICROSOFT.KEYVAULT"
      | where OperationName == "SecretNearExpiry" or OperationName == "SecretExpired"
      | project TimeGenerated, Resource, OperationName, ResultDescription
    KQL

    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0
  }

  action {
    action_groups = [azurerm_monitor_action_group.finops[0].id]
  }

  tags = local.common_tags
}

# ── KV Auto-Hardening (MCSB NS-2 / NS-3) ─────────────────
# Locks the KV down AFTER secrets + PE are created:
#  - publicNetworkAccess = Disabled (no internet entrypoint)
#  - networkAcls.defaultAction = Deny
#  - Only the PE in the VNet can reach the KV from now on.
# To run terraform plan/apply afterwards, use a self-hosted
# runner in the VNet, OR temporarily re-enable public access:
#   az keyvault update -n <kv-name> --public-network-access Enabled
resource "azapi_update_resource" "kv_harden" {
  # KV network hardening (publicNetworkAccess=Disabled + defaultAction=Deny).
  # OFF by default: Private Endpoint already isolates the KV, and Disabled
  # breaks CI/CD from GitHub-hosted runners (Mode B apply, re-apply, destroy).
  # Opt-in via var.enable_kv_harden=true when using a self-hosted runner in
  # the VNet or Azure DevOps private agent. See README-GITHUB-OIDC.md Mode B.
  # Mode B gate: also skip when attached to an existing baseline (KV is shared).
  count       = var.enable_kv_harden && var.existing_key_vault_id == "" ? 1 : 0
  type        = "Microsoft.KeyVault/vaults@2023-07-01"
  resource_id = local.key_vault_id

  body = {
    properties = {
      publicNetworkAccess = "Disabled"
      networkAcls = {
        defaultAction = "Deny"
        bypass        = "AzureServices"
      }
    }
  }

  depends_on = [module.private_endpoint_kv, azurerm_key_vault_secret.redis_connection_string]
}
