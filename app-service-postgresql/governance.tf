# ============================================================
# AETHRONOPS v3 — ENTERPRISE GOVERNANCE
# Pattern  : app-service-postgresql / production
# Tier     : production
# ============================================================
# Resource locks, immutable audit storage, rotation policies.
# Aligned with: ISO 27001 A.8.3, CIS Azure 1.3/3.1, SOC 2 CC6.1,
#               ANSSI PGSSI-S, DORA Art.12, NIS2 Art.21(2)(e)
# ============================================================

# ──────────────────────────────────────────────────────────
# RESOURCE LOCK — Prevent accidental deletion (ISO 27001 A.8.3)
# Remove lock before terraform destroy: az lock delete --name ...
# ──────────────────────────────────────────────────────────
resource "azurerm_management_lock" "rg_lock" {
  count      = var.enable_resource_locks && var.existing_resource_group_name == "" ? 1 : 0 # Mode B skip: baseline already owns the RG
  name       = "lock-nodelete-${var.project_name}-${var.environment}"
  scope      = local.resource_group_id
  lock_level = "CanNotDelete"
  notes      = "AethronOps governance — prevent accidental deletion. Remove before terraform destroy."
  depends_on = [module.app_service, module.application_insights, module.backup_vault, module.key_vault, module.log_analytics, module.managed_identity, module.postgresql_flexible, module.storage_account]
}

resource "azurerm_management_lock" "kv_lock" {
  count      = var.enable_resource_locks && var.existing_key_vault_id == "" ? 1 : 0 # Mode B skip: baseline owns the KV
  name       = "lock-kv-${var.project_name}-${var.environment}"
  scope      = local.key_vault_id
  lock_level = "CanNotDelete"
  notes      = "AethronOps governance — Key Vault CanNotDelete lock."

  # Belt-and-suspenders: ensure the private endpoint (and any child
  # proxy connections on the KV) are fully created before the lock
  # activates. Azure lock propagation is async and has historically
  # raced with PE creation.
  depends_on = [module.private_endpoint_kv]
}

# ── DevOps group: least-privilege app code deploy (MS Learn 2026) ──
resource "azurerm_role_assignment" "devops_app_contributor" {
  count                = var.devops_group_object_id != "" ? 1 : 0
  scope                = local.resource_group_id
  role_definition_name = "Website Contributor"
  principal_id         = var.devops_group_object_id
  principal_type       = "Group"
}

resource "azurerm_role_assignment" "devops_web_plan_contributor" {
  count                = var.devops_group_object_id != "" ? 1 : 0
  scope                = local.resource_group_id
  role_definition_name = "Web Plan Contributor"
  principal_id         = var.devops_group_object_id
  principal_type       = "Group"
}

resource "azurerm_role_assignment" "devops_kv_secrets_officer" {
  count                = var.devops_group_object_id != "" ? 1 : 0
  scope                = local.key_vault_id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = var.devops_group_object_id
  principal_type       = "Group"
}

resource "azurerm_management_lock" "psql_lock" {
  count      = var.enable_resource_locks ? 1 : 0
  name       = "lock-psql-${var.project_name}-${var.environment}"
  scope      = module.postgresql_flexible.resource_id
  lock_level = "CanNotDelete"
  notes      = "AethronOps governance — PostgreSQL CanNotDelete lock."
}

resource "azurerm_management_lock" "storage_lock" {
  count      = var.enable_resource_locks ? 1 : 0
  name       = "lock-storage-${var.project_name}-${var.environment}"
  scope      = module.storage_account.resource_id
  lock_level = "CanNotDelete"
  notes      = "AethronOps governance — Storage Account CanNotDelete lock. Deletion = data loss (blobs, audit logs, WORM)."
}

resource "azurerm_management_lock" "log_lock" {
  count      = var.enable_resource_locks && var.existing_log_analytics_id == "" ? 1 : 0 # Mode B skip: baseline owns the Log Analytics
  name       = "lock-log-${var.project_name}-${var.environment}"
  scope      = local.log_analytics_id
  lock_level = "CanNotDelete"
  notes      = "AethronOps governance — Log Analytics CanNotDelete lock. Deletion = loss of audit logs (DORA Art.13, NIS2)."
}

resource "azurerm_management_lock" "backup_lock" {
  count      = var.enable_resource_locks ? 1 : 0
  name       = "lock-backup-${var.project_name}-${var.environment}"
  scope      = module.backup_vault.resource_id
  lock_level = "CanNotDelete"
  notes      = "AethronOps governance — Backup Vault CanNotDelete lock. Deletion = loss of backups (DORA Art.12, BR-1/BR-2)."
}

resource "azurerm_management_lock" "app_lock" {
  count      = var.enable_resource_locks ? 1 : 0
  name       = "lock-app-${var.project_name}-${var.environment}"
  scope      = module.app_service.resource_id
  lock_level = "CanNotDelete"
  notes      = "AethronOps governance — App Service CanNotDelete lock (MCSB AM-2)."
}

# ──────────────────────────────────────────────────────────
# IMMUTABLE AUDIT STORAGE — Write-Once-Read-Many (WORM)
# 90-day legal retention for audit trail integrity
# SOC 2 CC7.2, DORA Art.12/13, ISO 27001 A.8.10
# ──────────────────────────────────────────────────────────
resource "azurerm_storage_container" "audit_logs" {
  name                  = "audit-logs"
  storage_account_id    = module.storage_account.resource_id
  container_access_type = "private"
}

# Time-based immutability — DORA Art.12, SOC 2 CC7.2
# Blobs cannot be modified or deleted during retention period.
# WARNING: Once locked, this policy CANNOT be shortened or removed.
resource "azurerm_storage_container_immutability_policy" "audit_worm" {
  storage_container_resource_manager_id = azurerm_storage_container.audit_logs.id
  immutability_period_in_days           = 90
}

# Lifecycle cost optimization for audit blobs is handled by the
# unified storage_management_policy in finops.tf (Azure allows only
# ONE management policy per storage account).

# ──────────────────────────────────────────────────────────
# KEY VAULT ROTATION REMINDER — Automated expiry notification
# Secrets expire after 360 days, notify 90 days before
# ISO 27001 A.8.24 (secret lifecycle), CIS Azure 8.4
# ──────────────────────────────────────────────────────────
variable "kv_secret_expiry_days" {
  description = "Days until Key Vault secrets expire (rotation cycle)"
  type        = number
  default     = 360
}

variable "kv_notify_days_before_expiry" {
  description = "Days before expiry to send notification"
  type        = number
  default     = 90
}

# ──────────────────────────────────────────────────────────
# AZURE POLICY — Enterprise security guardrails
# Built-in policies assigned at Resource Group scope.
# Default mode: Audit (detect violations without blocking).
# Set policy_enforcement_mode = true for Deny mode.
# MCSB AM-2 (approved services), NS-2 (secure endpoints)
# ──────────────────────────────────────────────────────────

# Policy: Require tags on resources (AM-2, governance)
resource "azurerm_resource_group_policy_assignment" "require_tags" {
  count = var.enable_resource_locks && var.existing_resource_group_name == "" ? 1 : 0 # Mode B skip: baseline already owns the RG

  name                 = "pol-require-tags-${var.environment}"
  resource_group_id    = local.resource_group_id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/871b6d14-10aa-478d-b590-94f262ecfa99"
  display_name         = "Require environment tag on resources"
  enforce              = var.policy_enforcement_mode

  parameters = jsonencode({
    tagName = { value = "environment" }
  })
}

# Policy: Enforce HTTPS on Storage Accounts (DP-3)
resource "azurerm_resource_group_policy_assignment" "enforce_https_storage" {
  count = var.enable_resource_locks && var.existing_resource_group_name == "" ? 1 : 0 # Mode B skip: baseline already owns the RG

  name                 = "pol-https-storage-${var.environment}"
  resource_group_id    = local.resource_group_id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/404c3081-a854-4457-ae30-26a93ef643f9"
  display_name         = "Secure transfer to storage accounts should be enabled"
  enforce              = var.policy_enforcement_mode
}

# Policy: Enforce TLS 1.2 minimum (DP-3)
resource "azurerm_resource_group_policy_assignment" "enforce_tls" {
  count = var.enable_resource_locks && var.existing_resource_group_name == "" ? 1 : 0 # Mode B skip: baseline already owns the RG

  name                 = "pol-tls12-${var.environment}"
  resource_group_id    = local.resource_group_id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/f0e6e85b-9b9f-4a4b-b67b-f730d42f1b0b"
  display_name         = "Latest TLS version should be used"
  enforce              = var.policy_enforcement_mode
}

# Policy: Deny Public IP creation (NS-2, premium only)
resource "azurerm_resource_group_policy_assignment" "deny_public_ip" {
  count = var.enable_resource_locks && var.existing_resource_group_name == "" ? 1 : 0 # Mode B skip: baseline already owns the RG

  name                 = "pol-deny-pip-${var.environment}"
  resource_group_id    = local.resource_group_id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/6c112d4e-5bc7-47ae-a041-ea2d9dccd749"
  display_name         = "Not allowed resource types — Public IP"
  enforce              = var.policy_enforcement_mode

  parameters = jsonencode({
    listOfResourceTypesNotAllowed = { value = ["Microsoft.Network/publicIPAddresses"] }
  })
}

# ──────────────────────────────────────────────────────────
# BACKUP HEALTH ALERTS — MCSB BR-3 (Monitor backups)
# Alerts on backup job failures for all protected resources.
# DORA Art.12: backup policies must be monitored continuously.
# ──────────────────────────────────────────────────────────
resource "azurerm_monitor_metric_alert" "backup_failure" {
  count = var.enable_resource_locks ? 1 : 0 # same lifecycle as governance

  name                = "alert-backup-failure-${local.name_prefix}"
  resource_group_name = local.resource_group_name
  scopes              = [module.backup_vault.resource_id]
  description         = "Backup job failed — investigate immediately (MCSB BR-3, DORA Art.12)"
  severity            = 1 # Critical
  frequency           = "PT1H"
  window_size         = "PT6H"

  criteria {
    # Brick "backup-vault" deploys AVM avm-res-recoveryservices-vault,
    # which creates a Microsoft.RecoveryServices/vaults resource — not
    # a Microsoft.DataProtection/BackupVaults. The metric_namespace
    # must match the actual Azure resource type, not the marketing name.
    metric_namespace = "Microsoft.RecoveryServices/vaults"
    metric_name      = "BackupHealthEvent"
    aggregation      = "Count"
    operator         = "GreaterThan"
    threshold        = 0

    dimension {
      name     = "HealthStatus"
      operator = "Include"
      values   = ["Unhealthy"]
    }
  }

  dynamic "action" {
    for_each = length(var.budget_alert_emails) > 0 ? [1] : []
    content {
      action_group_id = azurerm_monitor_action_group.finops[0].id
    }
  }

  tags = local.common_tags
}

# PostgreSQL Flexible Server — backup status alert
resource "azurerm_monitor_metric_alert" "pg_backup_status" {
  count = var.enable_resource_locks ? 1 : 0

  name                = "alert-pg-backup-${local.name_prefix}"
  resource_group_name = local.resource_group_name
  scopes              = [module.postgresql_flexible.resource_id]
  description         = "PostgreSQL backup failed — MCSB BR-3"
  severity            = 1
  frequency           = "PT1H"
  window_size         = "P1D"

  criteria {
    metric_namespace = "Microsoft.DBforPostgreSQL/flexibleServers"
    metric_name      = "backup_storage_used"
    aggregation      = "Average"
    operator         = "LessThan"
    threshold        = 1 # 0 bytes = no backup happening
  }

  dynamic "action" {
    for_each = length(var.budget_alert_emails) > 0 ? [1] : []
    content {
      action_group_id = azurerm_monitor_action_group.finops[0].id
    }
  }

  tags = local.common_tags
}
