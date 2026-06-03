# ============================================================
# AETHRONOPS v3 — WIRING
# Pattern  : app-service-sql / production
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
resource "azurerm_role_assignment" "app_keyvault_secrets" {
  scope                = local.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = module.app_service.system_assigned_mi_principal_id
  principal_type       = "ServicePrincipal"
  lifecycle { ignore_changes = [principal_type] }
}


# ──────────────────────────────────────────────────────────
# Database connection string stored in Key Vault
# Referenced by App Service via @Microsoft.KeyVault()
# ──────────────────────────────────────────────────────────
resource "azurerm_key_vault_secret" "database_url" {
  name            = "${var.project_name}-database-url"
  value           = "Server=tcp:${module.sql_database.resource.fully_qualified_domain_name},1433;Database=sqldb-${var.project_name};Authentication=Active Directory Managed Identity;Encrypt=yes;TrustServerCertificate=no;"
  key_vault_id    = local.key_vault_id
  content_type    = "text/plain"
  expiration_date = timeadd(timestamp(), "8760h") # 1 year rotation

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

resource "azurerm_role_assignment" "app_storage_blob" {
  scope                = module.storage_account.resource_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = module.app_service.system_assigned_mi_principal_id
  principal_type       = "ServicePrincipal"
  lifecycle { ignore_changes = [principal_type] }
}

# ──────────────────────────────────────────────────────────
# Role assignment: Managed Identity → Redis Cache (shared/brownfield)
# ──────────────────────────────────────────────────────────
resource "azurerm_role_assignment" "mi_redis" {
  count                = var.existing_redis_cache_id != "" ? 1 : 0
  scope                = var.existing_redis_cache_id
  role_definition_name = "Redis Cache Contributor"
  principal_id         = module.managed_identity.principal_id
  principal_type       = "ServicePrincipal"
  lifecycle { ignore_changes = [principal_type] }
}

# ──────────────────────────────────────────────────────────
# Redis connection string (shared/brownfield) — data source lookup
# Bug-Catalog-2: name + RG are derived from the resource ID,
# not from separate vars. The user only sets existing_redis_cache_id.
# ──────────────────────────────────────────────────────────
locals {
  _redis_id_parts        = var.existing_redis_cache_id != "" ? split("/", var.existing_redis_cache_id) : []
  _redis_brownfield_rg   = length(local._redis_id_parts) > 4 ? local._redis_id_parts[4] : ""
  _redis_brownfield_name = length(local._redis_id_parts) > 0 ? local._redis_id_parts[length(local._redis_id_parts) - 1] : ""
}

data "azurerm_redis_cache" "shared" {
  count               = var.existing_redis_cache_id != "" ? 1 : 0
  name                = local._redis_brownfield_name
  resource_group_name = local._redis_brownfield_rg
}

resource "azurerm_key_vault_secret" "redis_connection_string" {
  count           = var.existing_redis_cache_id != "" ? 1 : 0
  name            = "${var.project_name}-redis-connection-string"
  value           = data.azurerm_redis_cache.shared[0].primary_connection_string
  key_vault_id    = local.key_vault_id
  content_type    = "text/plain"
  expiration_date = timeadd(timestamp(), "8760h")

  depends_on = [module.key_vault, azurerm_role_assignment.mi_keyvault_secrets]

  lifecycle { ignore_changes = [expiration_date] }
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

resource "azurerm_monitor_diagnostic_setting" "diag_app_service" {
  name                       = trimsuffix(substr("diag-app-service-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = module.app_service.resource_id
  log_analytics_workspace_id = local.log_analytics_id

  enabled_log {
    category_group = "allLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "diag_sql_database" {
  name                       = trimsuffix(substr("diag-sql-database-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = module.sql_database.resource_id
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


# ══════════════════════════════════════════════════════════
# THREAT DETECTION ALERTS — MCSB LT-1, NIS2 Art.21(2)(b)
# Detect anomalous database access, injection attempts,
# and suspicious application behavior.
# ══════════════════════════════════════════════════════════

# SQL Server — Advanced Threat Protection (MCSB LT-1)
# Detects: SQL injection, anomalous access, brute force, data exfiltration
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "sql_threat_detection" {
  count = var.enable_finops && length(var.budget_alert_emails) > 0 ? 1 : 0

  name                = "alert-sql-threat-${local.name_prefix}"
  resource_group_name = local.resource_group_name
  location            = var.location
  description         = "Suspicious SQL activity detected — potential injection or anomalous access (MCSB LT-1, DORA Art.10)"
  severity            = 1 # Critical
  enabled             = true

  scopes                = [local.log_analytics_id]
  evaluation_frequency  = "PT5M"
  window_duration       = "PT5M"
  skip_query_validation = true # BUG-024: AzureDiagnostics columns only exist after first SQL audit events

  criteria {
    query = <<-KQL
      AzureDiagnostics
      | where ResourceProvider == "MICROSOFT.SQL"
      | where Category == "SQLSecurityAuditEvents"
      | where action_name_s has_any ("BATCH_COMPLETED", "LOGIN_FAILED")
      | where client_ip_s != "0.0.0.0"
      | summarize FailedLogins = countif(action_name_s == "LOGIN_FAILED"),
                  SuspiciousQueries = countif(statement_s has_any ("UNION", "DROP", "xp_cmdshell", "--", "EXEC("))
        by bin(TimeGenerated, 5m), client_ip_s, server_principal_name_s
      | where FailedLogins > 5 or SuspiciousQueries > 0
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

# App Service — Suspicious request pattern detection (MCSB LT-1)
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "app_threat_detection" {
  count = var.enable_finops && length(var.budget_alert_emails) > 0 ? 1 : 0

  name                = "alert-app-threat-${local.name_prefix}"
  resource_group_name = local.resource_group_name
  location            = var.location
  description         = "Suspicious App Service activity — high 4xx/5xx rate or potential attack pattern (MCSB LT-1)"
  severity            = 2 # Warning
  enabled             = true

  scopes                = [local.log_analytics_id]
  evaluation_frequency  = "PT5M"
  window_duration       = "PT5M"
  skip_query_validation = true # BUG-024: AppServiceHTTPLogs table only exists after first HTTP requests

  criteria {
    query = <<-KQL
      AppServiceHTTPLogs
      | where ScStatus >= 400
      | summarize ErrorCount = count(), Distinct4xx = dcountif(CsUriStem, ScStatus >= 400 and ScStatus < 500)
        by bin(TimeGenerated, 5m), CIp
      | where ErrorCount > 100 or Distinct4xx > 20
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

# ══════════════════════════════════════════════════════════
# AUTOSCALING — App Service Plan (WAF Performance + Reliability)
# Scale out on CPU > 70%, scale in on CPU < 30%.
# Prevents SPOF and handles traffic spikes automatically.
# ══════════════════════════════════════════════════════════

resource "azurerm_monitor_autoscale_setting" "app" {
  count               = var.enable_autoscale ? 1 : 0
  name                = "autoscale-${local.name_prefix}"
  resource_group_name = local.resource_group_name
  location            = var.location
  target_resource_id  = azurerm_service_plan.app_service_plan.id
  enabled             = true

  profile {
    name = "default"

    capacity {
      default = 2
      minimum = 1
      maximum = 10
    }

    # Scale OUT: CPU > 70% over 5 min
    rule {
      metric_trigger {
        metric_name        = "CpuPercentage"
        metric_resource_id = azurerm_service_plan.app_service_plan.id
        operator           = "GreaterThan"
        threshold          = 70
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = "PT5M"
        time_aggregation   = "Average"
      }
      scale_action {
        direction = "Increase"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = "PT5M"
      }
    }

    # Scale IN: CPU < 30% over 10 min
    rule {
      metric_trigger {
        metric_name        = "CpuPercentage"
        metric_resource_id = azurerm_service_plan.app_service_plan.id
        operator           = "LessThan"
        threshold          = 30
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = "PT10M"
        time_aggregation   = "Average"
      }
      scale_action {
        direction = "Decrease"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = "PT10M"
      }
    }

    # Scale OUT: Memory > 80% over 5 min
    rule {
      metric_trigger {
        metric_name        = "MemoryPercentage"
        metric_resource_id = azurerm_service_plan.app_service_plan.id
        operator           = "GreaterThan"
        threshold          = 80
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = "PT5M"
        time_aggregation   = "Average"
      }
      scale_action {
        direction = "Increase"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = "PT5M"
      }
    }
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
