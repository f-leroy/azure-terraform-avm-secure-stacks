# ============================================================
# AETHRONOPS v3 — REDIS
# Pattern  : platform-baseline / production
# Tier     : production
# ============================================================
# DO NOT EDIT MANUALLY — Regenerate via AethronOps
# ============================================================

# ──────────────────────────────────────────────────────────
# BRICK : REDIS-CACHE
# Module AVM : Azure/avm-res-cache-redis/azurerm
# Version    : ~> 0.4
# Azure Cache for Redis is the managed high-performance
# cache service for Azure. It accelerates applications with
# a distributed in-memory cache.
# AethronOps configures:
# -> TLS 1.2 minimum, SSL port only
# -> Family and capacity based on tier
# -> Zone redundancy in Premium
# -> Diagnostic settings to Log Analytics
# CAF : DATA-1, SEC-3
# WAF : DP-3, NS-2, DP-1
# RGPD : ART-21-2a, ART-21-2d
# ──────────────────────────────────────────────────────────
module "redis_cache" {
  source  = "Azure/avm-res-cache-redis/azurerm"
  version = "~> 0.4"
  count   = var.enable_shared_redis ? 1 : 0

  name                = "${trimsuffix(substr("redis-${local.name_prefix}", 0, 58), "-")}-${random_string.storage_suffix.result}"
  location            = var.location
  resource_group_name = local.resource_group_name

  sku_name                      = "Standard"
  capacity                      = 1
  redis_version                 = 6
  enable_non_ssl_port           = false
  minimum_tls_version           = "1.2"
  public_network_access_enabled = false
  zones                         = [] # Standard SKU does not support Availability Zones

  # Managed Identity — replace access keys (MCSB IM-1)
  managed_identities = {
    system_assigned = true
  }

  # Standard: memory policy + keyspace notifications
  redis_configuration = {
    maxmemory_policy       = "volatile-lru"
    notify_keyspace_events = "KEA"
  }

  # Standard: scheduled maintenance window (set of objects — feedback #25)
  patch_schedule = [{
    day_of_week    = "Sunday"
    start_hour_utc = 2
  }]

  tags             = local.common_tags
  enable_telemetry = false
}
