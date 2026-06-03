# ============================================================
# AETHRONOPS v3 — DIAGNOSTICS
# Pattern  : container-apps-mongodb / production
# Tier     : production
# ============================================================
# DO NOT EDIT MANUALLY — Regenerate via AethronOps
# ============================================================

# ──────────────────────────────────────────────────────────
# BRICK : SUBSCRIPTION-DIAGNOSTIC
# Resource :  (native azurerm)
# CAF : LT-3, LT-5
# RGPD : ART-21-2b
# ──────────────────────────────────────────────────────────
resource "azurerm_monitor_diagnostic_setting" "subscription" {
  name                       = trimsuffix(substr("diag-sub-${local.name_prefix}", 0, 90), "-")
  target_resource_id         = "/subscriptions/${data.azurerm_client_config.current.subscription_id}"
  log_analytics_workspace_id = local.log_analytics_id

  enabled_log {
    category = "Administrative"
  }
  enabled_log {
    category = "Security"
  }
  enabled_log {
    category = "ServiceHealth"
  }
  enabled_log {
    category = "Alert"
  }
}
