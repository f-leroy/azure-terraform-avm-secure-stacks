# ============================================================
# AETHRONOPS v3 — NATGATEWAY
# Pattern  : platform-baseline / production
# Tier     : production
# ============================================================
# DO NOT EDIT MANUALLY — Regenerate via AethronOps
# ============================================================

# ──────────────────────────────────────────────────────────
# BRICK : NAT-GATEWAY
# Module AVM : Azure/avm-res-network-natgateway/azurerm
# Version    : ~> 0.3
# CAF : NET-1, NAMING-1
# WAF : NS-1, NS-2
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "nat_gateway" {
  source  = "Azure/avm-res-network-natgateway/azurerm"
  version = "~> 0.3"
  count   = var.enable_nat_gateway ? 1 : 0

  name      = trimsuffix(substr("ng-${local.name_prefix}", 0, 80), "-")
  location  = var.location
  parent_id = local.resource_group_id

  idle_timeout_in_minutes = 10
  sku_name                = "Standard"

  tags             = local.common_tags
  enable_telemetry = false
}
