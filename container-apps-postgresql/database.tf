# ============================================================
# AETHRONOPS v3 — DATABASE
# Pattern  : container-apps-postgresql / production
# Tier     : production
# ============================================================
# DO NOT EDIT MANUALLY — Regenerate via AethronOps
# ============================================================

# ──────────────────────────────────────────────────────────
# BRICK : POSTGRESQL-FLEXIBLE
# Module AVM : Azure/avm-res-dbforpostgresql-flexibleserver/azurerm
# Version    : 0.2.0
# PostgreSQL Flexible Server PaaS for Django, Rails, Node.js+pg.
# Scheduled stop to reduce costs, built-in cross-zone HA.
# CAF : DATA-1, DATA-2
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/postgresql
# MCSB : DP-4, NS-2, DP-3
# Ref : https://learn.microsoft.com/security/benchmark/azure/mcsb-data-protection
# RGPD : ART-32
# NIS2 : ART-21-2c, ART-21-2e
# ──────────────────────────────────────────────────────────
module "postgresql_flexible" {
  source  = "Azure/avm-res-dbforpostgresql-flexibleserver/azurerm"
  version = "0.2.0"

  name                = "${trimsuffix(substr("psql-${local.name_prefix}", 0, 58), "-")}-${random_string.storage_suffix.result}"
  location            = var.location
  resource_group_name = local.resource_group_name

  administrator_login           = var.enable_db_passwordless ? null : var.postgresql_admin_login
  administrator_password        = var.enable_db_passwordless ? null : random_password.pg_admin.result
  sku_name                      = var.postgresql_sku
  storage_mb                    = var.postgresql_storage_mb
  storage_tier                  = "P10"
  auto_grow_enabled             = var.db_storage_autogrow
  server_version                = var.postgresql_version
  backup_retention_days         = var.postgresql_backup_retention_days
  geo_redundant_backup_enabled  = false
  public_network_access_enabled = false
  # Scheduled maintenance window (day + hour UTC)
  # Azure applies patches with <30s downtime, 5-day advance notice
  maintenance_window = var.db_maintenance_day == "" ? null : {
    day_of_week  = var.db_maintenance_day == "Sunday" ? 0 : var.db_maintenance_day == "Monday" ? 1 : var.db_maintenance_day == "Tuesday" ? 2 : var.db_maintenance_day == "Wednesday" ? 3 : var.db_maintenance_day == "Thursday" ? 4 : var.db_maintenance_day == "Friday" ? 5 : 6
    start_hour   = var.db_maintenance_hour
    start_minute = 0
  }
  zone = var.enable_high_availability && !startswith(var.postgresql_sku, "B_") ? "1" : null
  high_availability = var.enable_high_availability && !startswith(var.postgresql_sku, "B_") ? {
    mode                      = "ZoneRedundant"
    standby_availability_zone = "2"
  } : null
  delegated_subnet_id = local.subnet_data_id
  private_dns_zone_id = local.effective_private_dns_zone_psql_id

  # Entra ID-only authentication (passwordless) — 2026 Zero Trust baseline
  # Toggle enable_db_passwordless in tfvars to disable if client has legacy apps
  authentication = var.enable_db_passwordless ? {
    active_directory_auth_enabled = true
    password_auth_enabled         = false
    tenant_id                     = data.azurerm_client_config.current.tenant_id
    } : {
    active_directory_auth_enabled = true
    password_auth_enabled         = true
    tenant_id                     = data.azurerm_client_config.current.tenant_id
  }

  # Entra ID admin = Entra Group (Microsoft CAF 2026 recommendation)
  # The group contains the App Service MI + any humans in var.db_admin_members.
  # This lets humans connect with their Entra identity AND keeps the MI working
  # for app passwordless access. See db-admins.tf for group definition.
  ad_administrator = var.enable_db_passwordless ? {
    group_admin = {
      tenant_id      = data.azurerm_client_config.current.tenant_id
      object_id      = azuread_group.db_admins[0].object_id
      principal_name = azuread_group.db_admins[0].display_name
      principal_type = "Group"
    }
    } : {
    mi_admin = {
      tenant_id      = data.azurerm_client_config.current.tenant_id
      object_id      = module.managed_identity.principal_id
      principal_name = module.managed_identity.resource_name
      principal_type = "ServicePrincipal"
    }
  }

  # Security hardening via server_configuration (PG 16)
  # PgBouncer is merged conditionally — Azure rejects the key on Burstable SKUs
  server_configuration = merge(
    startswith(var.postgresql_sku, "B_") ? {} : {
      pgbouncer_enabled = { name = "pgbouncer.enabled", config = "true" }
    },
    {
      require_ssl         = { name = "require_secure_transport", config = "ON" }
      ssl_min_version     = { name = "ssl_min_protocol_version", config = "TLSv1.3" }
      log_checkpoints     = { name = "log_checkpoints", config = "ON" }
      log_connections     = { name = "log_connections", config = "ON" }
      log_disconnections  = { name = "log_disconnections", config = "ON" }
      log_statement       = { name = "log_statement", config = "all" }
      shared_preload      = { name = "shared_preload_libraries", config = "pgaudit,pg_stat_statements" }
      pgaudit_log         = { name = "pgaudit.log", config = "ALL" }
      pg_stat_track       = { name = "pg_stat_statements.track", config = "all" }
      password_encryption = { name = "password_encryption", config = "scram-sha-256" }
    }
  )
  # Entra ID (AAD) auth — assign AD admin post-deployment (MCSB IM-1/IM-3)

  # NOTE: Entra ID authentication for PostgreSQL is configured via
  # server_configuration parameters, not a separate authentication block
  # (AVM module does not expose an "authentication" input — feedback #32)

  # Override AVM default (AllowAll 0.0.0.0-255.255.255.255) — MCSB NS-2
  # Allow Azure Services only (App Service → PostgreSQL via Azure backbone)
  firewall_rules = {
    allow_azure_services = {
      name             = "AllowAzureServices"
      start_ip_address = "0.0.0.0"
      end_ip_address   = "0.0.0.0"
    }
  }

  diagnostic_settings = {
    default = {
      name                  = trimsuffix(substr("diag-postgresql_flexible-${local.name_prefix}", 0, 90), "-")
      workspace_resource_id = local.log_analytics_id
      log_groups            = ["allLogs"]
    }
  }

  tags             = local.common_tags
  enable_telemetry = false
}
