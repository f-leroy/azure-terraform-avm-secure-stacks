# ============================================================
# AETHRONOPS v3 — WIRING
# Pattern  : container-apps-mongodb / production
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
# Database connection string stored in Key Vault
# Referenced by App Service via @Microsoft.KeyVault()
# ──────────────────────────────────────────────────────────
# MongoDB connection string (mongodb+srv format with private endpoint FQDN)
resource "azurerm_key_vault_secret" "database_url" {
  name            = "${var.project_name}-database-url"
  value           = "mongodb+srv://${var.mongodb_admin_login}:${urlencode(random_password.mongo_admin.result)}@${module.mongo_cluster.mongo_cluster_name}.mongocluster.cosmos.azure.com/${var.project_name}?tls=true&authMechanism=SCRAM-SHA-256&retrywrites=false&maxIdleTimeMS=120000"
  key_vault_id    = local.key_vault_id
  content_type    = "text/plain"
  expiration_date = timeadd(timestamp(), "8760h") # 1 year rotation

  depends_on = [module.key_vault, azurerm_role_assignment.mi_keyvault_secrets]

  lifecycle { ignore_changes = [expiration_date] }
}

# Separate secret for the admin password (rotation + debugging)
resource "azurerm_key_vault_secret" "db_admin_password" {
  name            = "${var.project_name}-db-admin-password"
  value           = random_password.mongo_admin.result
  key_vault_id    = local.key_vault_id
  content_type    = "text/plain"
  expiration_date = timeadd(timestamp(), "8760h")

  depends_on = [module.key_vault, azurerm_role_assignment.mi_keyvault_secrets]

  lifecycle { ignore_changes = [expiration_date] }
}

# ──────────────────────────────────────────────────────────
# Role assignment: Managed Identity → Storage Account
# Allows passwordless access to blob storage.
# ──────────────────────────────────────────────────────────
resource "azurerm_role_assignment" "mi_storage_blob" {
  scope                = module.storage_account.resource_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = module.managed_identity.principal_id
  principal_type       = "ServicePrincipal"
  lifecycle { ignore_changes = [principal_type] }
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

resource "azurerm_monitor_diagnostic_setting" "diag_storage_account" {
  name                       = trimsuffix(substr("diag-storage-account-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = module.storage_account.resource_id
  log_analytics_workspace_id = local.log_analytics_id

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "diag_container_app_environment" {
  name                       = trimsuffix(substr("diag-container-app-environment-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = module.container_app_environment.resource_id
  log_analytics_workspace_id = local.log_analytics_id

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "diag_container_app" {
  name                       = trimsuffix(substr("diag-container-app-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = module.container_app.resource_id
  log_analytics_workspace_id = local.log_analytics_id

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

  depends_on = [module.private_endpoint_kv, azurerm_key_vault_secret.database_url]
}
