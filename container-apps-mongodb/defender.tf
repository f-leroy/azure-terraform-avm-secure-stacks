# ============================================================
# AETHRONOPS v3 — DEFENDER
# Pattern  : container-apps-mongodb / production
# Tier     : production
# ============================================================
# DO NOT EDIT MANUALLY — Regenerate via AethronOps
# ============================================================

# ──────────────────────────────────────────────────────────
# BRICK : SECURITY-CONTACT
# Resource :  (native azurerm)
# CAF : IR-2
# RGPD : ART-21-2b
# ──────────────────────────────────────────────────────────
resource "azurerm_security_center_contact" "main" {
  count = var.enable_security_contact ? 1 : 0

  name                = "default"
  email               = var.security_contact_email
  alert_notifications = true
  alerts_to_admins    = true
}

# ──────────────────────────────────────────────────────────
# BRICK : DEFENDER-PLANS
# Resource :  (native azurerm)
# CAF : LT-1, ES-1, DP-2
# RGPD : ART-21-2b, ART-21-2e
# ──────────────────────────────────────────────────────────
resource "azurerm_security_center_subscription_pricing" "cloudposture" {
  count = var.enable_defender_plans ? 1 : 0

  tier          = "Standard"
  resource_type = "CloudPosture"
}

resource "azurerm_security_center_subscription_pricing" "keyvaults" {
  count = var.enable_defender_plans ? 1 : 0

  tier          = "Standard"
  resource_type = "KeyVaults"
}

resource "azurerm_security_center_subscription_pricing" "storageaccounts" {
  count = var.enable_defender_plans ? 1 : 0

  tier          = "Standard"
  resource_type = "StorageAccounts"
  subplan       = "DefenderForStorageV2"
}

resource "azurerm_security_center_subscription_pricing" "appservices" {
  count = var.enable_defender_plans ? 1 : 0

  tier          = "Standard"
  resource_type = "AppServices"
}

