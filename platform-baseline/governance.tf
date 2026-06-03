# ============================================================
# AETHRONOPS v3 — ENTERPRISE GOVERNANCE
# Pattern  : platform-baseline / production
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
  depends_on = [module.backup_vault, module.key_vault, module.log_analytics, module.managed_identity, module.nat_gateway, module.network_security_group_app, module.network_security_group_data, module.network_security_group_pe, module.redis_cache, module.route_table, module.virtual_network]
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

resource "azurerm_management_lock" "vnet_lock" {
  count      = var.enable_resource_locks && var.enable_vnet_lock && var.existing_vnet_id == "" ? 1 : 0
  name       = "lock-vnet-${var.project_name}-${var.environment}"
  scope      = module.virtual_network[0].resource_id
  lock_level = "CanNotDelete"
  notes      = "AethronOps governance — VNet CanNotDelete lock (OPT-IN). Blocks subnet delegation for new workloads. Disable before adding PG Flex / Container Apps / App Service VNet integration."
}

# ── Entra group RBAC: Resource Group + Subscription scope ──
# Roles validated against CAF Identity + CIS Azure Foundations v3.0 (2026).
# NOTE: use "Role Based Access Control Administrator" instead of
# "User Access Administrator" — least-privilege per CAF 2026 refresh.
resource "azurerm_role_assignment" "platform_admins_rg_contributor" {
  count                = var.platform_admins_group_object_id != "" ? 1 : 0
  scope                = local.resource_group_id
  role_definition_name = "Contributor"
  principal_id         = var.platform_admins_group_object_id
  principal_type       = "Group"
}

resource "azurerm_role_assignment" "platform_admins_rg_rbac_admin" {
  count                = var.platform_admins_group_object_id != "" ? 1 : 0
  scope                = local.resource_group_id
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = var.platform_admins_group_object_id
  principal_type       = "Group"
}

resource "azurerm_role_assignment" "developers_rg_reader" {
  count                = var.developers_group_object_id != "" ? 1 : 0
  scope                = local.resource_group_id
  role_definition_name = "Reader"
  principal_id         = var.developers_group_object_id
  principal_type       = "Group"
}

resource "azurerm_role_assignment" "security_readers_rg_reader" {
  count                = var.security_readers_group_object_id != "" ? 1 : 0
  scope                = local.resource_group_id
  role_definition_name = "Reader"
  principal_id         = var.security_readers_group_object_id
  principal_type       = "Group"
}

resource "azurerm_role_assignment" "network_admins_rg_network_contributor" {
  count                = var.network_admins_group_object_id != "" ? 1 : 0
  scope                = local.resource_group_id
  role_definition_name = "Network Contributor"
  principal_id         = var.network_admins_group_object_id
  principal_type       = "Group"
}

# ── Subscription-scoped roles for security + finops ──
# These assignments are subscription-scoped (not RG) because the roles
# target sub-level resources (Defender findings, Cost Management data).
resource "azurerm_role_assignment" "security_readers_sub_defender" {
  count                = var.security_readers_group_object_id != "" ? 1 : 0
  scope                = "/subscriptions/${var.subscription_id}"
  role_definition_name = "Security Reader"
  principal_id         = var.security_readers_group_object_id
  principal_type       = "Group"
}

resource "azurerm_role_assignment" "finops_sub_cost_mgmt_reader" {
  count                = var.finops_group_object_id != "" ? 1 : 0
  scope                = "/subscriptions/${var.subscription_id}"
  role_definition_name = "Cost Management Reader"
  principal_id         = var.finops_group_object_id
  principal_type       = "Group"
}

# ── Entra group RBAC: Key Vault scope ──
resource "azurerm_role_assignment" "platform_admins_kv_admin" {
  count                = var.platform_admins_group_object_id != "" ? 1 : 0
  scope                = local.key_vault_id
  role_definition_name = "Key Vault Administrator"
  principal_id         = var.platform_admins_group_object_id
  principal_type       = "Group"
}

resource "azurerm_role_assignment" "developers_kv_secrets_user" {
  count                = var.developers_group_object_id != "" ? 1 : 0
  scope                = local.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = var.developers_group_object_id
  principal_type       = "Group"
}

resource "azurerm_role_assignment" "secret_readers_kv_secrets_user" {
  count                = var.secret_readers_group_object_id != "" ? 1 : 0
  scope                = local.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = var.secret_readers_group_object_id
  principal_type       = "Group"
}

resource "azurerm_management_lock" "redis_lock" {
  count      = var.enable_resource_locks && var.existing_redis_cache_id == "" && var.enable_shared_redis ? 1 : 0 # Mode B skip: baseline owns Redis
  name       = "lock-redis-${var.project_name}-${var.environment}"
  scope      = module.redis_cache[0].resource_id
  lock_level = "CanNotDelete"
  notes      = "AethronOps governance — Redis Cache CanNotDelete lock."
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

resource "azurerm_management_lock" "nat_gw_lock" {
  count      = var.enable_resource_locks && var.existing_nat_gateway_id == "" && var.enable_nat_gateway ? 1 : 0 # Mode B skip: baseline owns the NAT Gateway
  name       = "lock-ng-${var.project_name}-${var.environment}"
  scope      = module.nat_gateway[0].resource_id
  lock_level = "CanNotDelete"
  notes      = "AethronOps governance — NAT Gateway CanNotDelete lock. Deletion = loss of outbound connectivity for all associated subnets (MCSB NS-1)."
}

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
