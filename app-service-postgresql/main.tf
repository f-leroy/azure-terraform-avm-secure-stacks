# ============================================================
# AETHRONOPS v3 — GENERATED TERRAFORM
# Pattern  : app-service-postgresql / production
# Tier     : production
# Generated: auto
# ============================================================
#
# WARNING: This code is provided AS IS. It MUST be reviewed
# and validated by a qualified person (DevOps, Cloud Architect,
# or security team) before any deployment.
# NEVER run terraform apply on production without prior
# testing in dev/uat and approval from your RSSI/DPO.
#
# AethronOps is NOT responsible for:
#   - Azure costs incurred by deploying this code
#   - Security incidents, data breaches, or outages
#   - Regulatory non-compliance (NIS2, RGPD, DORA...)
#   - Any damage resulting from deploying without review
# See the Disclaimer section in README.md for full terms.
#
# ============================================================

terraform {
  required_version = ">= 1.12, < 2.0" # 1.11 required by AVM write-only attrs but has a bug serializing Ephemeral+Sensitive; 1.12 fixes it.
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.64"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.4"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.4"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.12"
    }
  }
}

provider "azurerm" {
  subscription_id     = var.subscription_id
  storage_use_azuread = true
  features {
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
    key_vault {
      # Recover soft-deleted secrets when re-creating them (Mode B re-applies
      # may hit secrets left soft-deleted by previous apply). Purge protection
      # stays enabled on the KV itself (enforced by AVM), only affects reuse.
      recover_soft_deleted_secrets      = true
      recover_soft_deleted_keys         = true
      recover_soft_deleted_certificates = true
    }
  }
}

provider "azapi" {}

provider "azuread" {}

provider "random" {}

resource "random_string" "storage_suffix" {
  length  = 4
  special = false
  upper   = false
}

# Admin password for PostgreSQL — auto-generated, stored in Key Vault
resource "random_password" "pg_admin" {
  length           = 24
  special          = true
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
  override_special = "!@#$%&*()-_=+"
}

data "azurerm_client_config" "current" {}

# ══════════════════════════════════════════════════════════
# PLATFORM REMOTE STATE — auto-wiring with platform-baseline
# Eliminates manual copy-paste of 12+ output values.
# Set platform_state_sa to enable (leave empty to use manual vars).
# ══════════════════════════════════════════════════════════

data "terraform_remote_state" "platform" {
  count   = var.platform_state_sa != "" ? 1 : 0
  backend = "azurerm"

  config = {
    resource_group_name  = var.platform_state_rg
    storage_account_name = var.platform_state_sa
    container_name       = "tfstate"
    key                  = var.platform_state_key
    use_azuread_auth     = true
  }
}

locals {
  # Platform auto-wiring: use remote state if available, fallback to manual vars
  _platform = try(data.terraform_remote_state.platform[0].outputs, {})
}

locals {
  # ── Enterprise Naming Convention ──────────────────────────────────
  # Pattern: {prefix}-[org]-[bu]-{project}-{env}-{region}-[instance]
  # Segments in [] are optional — set the variable to "" to skip.
  # All names forced to lowercase for Azure global resource compatibility.
  # Source: Microsoft CAF + Azure resource naming constraints
  #
  # Examples:
  #   PME:          kv-myapp-dev-weu-001           (org="", bu="")
  #   ETI:          kv-acme-myapp-prd-weu-001      (org="acme")
  #   Grand compte: kv-bnpf-fin-trading-prd-weu-001 (org="bnpf", bu="fin")
  name_parts = compact([
    var.org_code,
    var.business_unit,
    var.project_name,
    var.environment,
    var.region_short,
    var.instance_number != "" ? var.instance_number : null,
  ])
  name_prefix = lower(join("-", local.name_parts))
  name_slug   = lower(join("", [for s in local.name_parts : replace(s, "-", "")]))
  rg_name     = "rg-${local.name_prefix}"

  # ── Enterprise Tags ──────────────────────────────────────────────
  # Mandatory tags on EVERY resource (CAF governance + MCSB AM-1 + RGPD Art.30)
  # custom_tags allows enterprises to add their own mandatory tags without
  # modifying generated code (e.g. compliance_framework, ticket_number).
  # Azure tag limit: 50 per resource, but some services (Automation Account)
  # have lower limits. Keep common_tags ≤ 15 to stay safe everywhere.
  common_tags = merge(var.tags, {
    # ── Identity & ownership ──
    environment = var.environment
    project     = var.project_name
    owner       = var.owner
    cost_center = var.cost_center
    managed_by  = "terraform" # MCSB AM-1 — tooling provenance

    # ── Security & compliance ──
    data_classification = var.data_classification
    confidentiality     = var.confidentiality_level

    # ── Operations ──
    stack_type      = "app-service-postgresql"
    tier            = "production"
    deployment_date = "managed-by-ci" # Set by CI/CD pipeline or manual deploy
  })

  # ── Tag count hard-fail guard ───────────────────────────────────
  # Automation Account has a soft limit of 15 tags (vs 50 elsewhere).
  # Source: session-38 gotchas wiki + MS Learn subscription-service-limits.
  # Note: KV/SA name lengths are NOT guarded here — the engine uses
  # substr() at the resource level to truncate safely (KV max 23 chars,
  # SA max 24 chars by construction). See terraform_agent.py emit logic.
  _assert_tag_count = length(local.common_tags) <= 15 ? true : tobool("ERROR tag_count_exceeds_aa_limit: common_tags has ${length(local.common_tags)} entries, exceeds Automation Account soft limit of 15. Reduce var.tags custom entries.")
}

locals {
  # ── App Runtime Stack ────────────────────────────────────────
  # Resolves var.app_runtime + var.app_runtime_version into the
  # AVM application_stack object expected by avm-res-web-site.
  _runtime_map = {
    python = { python = { python_version = var.app_runtime_version } }
    node   = { node = { node_version = var.app_runtime_version } }
    dotnet = { dotnet = { dotnet_version = var.app_runtime_version } }
    java   = { java = { java_version = var.app_runtime_version } }
    php    = { php = { php_version = var.app_runtime_version } }
  }
  app_runtime_stack = local._runtime_map[var.app_runtime]

  # ── Brownfield helpers ──
  _use_remote = var.platform_state_sa != ""
}

locals {
  # ── Optional brownfield references ────────────────────────────────
  # When existing_xxx variables are set, the corresponding module is
  # skipped (count=0) and the existing resource ID is used instead.
  # Default: empty string = create new resource (greenfield behavior).
  resource_group_name = var.existing_resource_group_name != "" ? var.existing_resource_group_name : module.resource_group[0].name
  resource_group_id   = var.existing_resource_group_name != "" ? "/subscriptions/${var.subscription_id}/resourceGroups/${var.existing_resource_group_name}" : module.resource_group[0].resource_id
  log_analytics_id    = var.existing_log_analytics_id != "" ? var.existing_log_analytics_id : module.log_analytics[0].resource_id
  key_vault_id        = var.existing_key_vault_id != "" ? var.existing_key_vault_id : module.key_vault[0].resource_id
  key_vault_name      = var.existing_key_vault_id != "" ? element(split("/", var.existing_key_vault_id), length(split("/", var.existing_key_vault_id)) - 1) : module.key_vault[0].name
  key_vault_uri       = var.existing_key_vault_id != "" ? "https://${element(split("/", var.existing_key_vault_id), length(split("/", var.existing_key_vault_id)) - 1)}.vault.azure.net/" : module.key_vault[0].uri
}

# ══════════════════════════════════════════════════════════
# BROWNFIELD VNet — shared from platform-baseline
# Option A (recommended): auto-wired via terraform_remote_state
#   → set platform_state_sa in tfvars (3 variables only)
# Option B (manual): provide existing_vnet_name/rg/subnet vars
# ══════════════════════════════════════════════════════════

# Fallback data sources — used when remote state is not configured
data "azurerm_virtual_network" "shared" {
  count               = var.platform_state_sa == "" && var.existing_vnet_name != "" ? 1 : 0
  name                = var.existing_vnet_name
  resource_group_name = var.existing_vnet_rg
}

data "azurerm_subnet" "app" {
  count                = var.platform_state_sa == "" && var.existing_vnet_name != "" ? 1 : 0
  name                 = var.existing_subnet_app_name
  virtual_network_name = data.azurerm_virtual_network.shared[0].name
  resource_group_name  = var.existing_vnet_rg
}

data "azurerm_subnet" "pe" {
  count                = var.platform_state_sa == "" && var.existing_vnet_name != "" ? 1 : 0
  name                 = "snet-pe"
  virtual_network_name = data.azurerm_virtual_network.shared[0].name
  resource_group_name  = var.existing_vnet_rg
}

data "azurerm_subnet" "data" {
  count                = var.platform_state_sa == "" && var.existing_vnet_name != "" ? 1 : 0
  name                 = "snet-data"
  virtual_network_name = data.azurerm_virtual_network.shared[0].name
  resource_group_name  = var.existing_vnet_rg
}

locals {
  # Unified VNet/subnet references
  # Priority: 1) remote state (Mode A)
  #           2) explicit Resource ID via var.existing_vnet_id (Mode B)
  #           3) manual data source via existing_vnet_name+rg (Mode C)
  # All three empty = plan fails loudly (configure one before apply).
  _use_manual       = var.platform_state_sa == "" && var.existing_vnet_name != ""
  _use_id           = var.existing_vnet_id != ""
  _app_subnet_name  = var.existing_subnet_app_name != "" ? var.existing_subnet_app_name : "snet-app-001"
  _pe_subnet_name   = var.existing_subnet_pe_name != "" ? var.existing_subnet_pe_name : "snet-pe"
  _data_subnet_name = var.existing_subnet_data_name != "" ? var.existing_subnet_data_name : "snet-data"
  vnet_id           = local._use_remote ? local._platform["vnet_id"] : local._use_id ? var.existing_vnet_id : local._use_manual ? data.azurerm_virtual_network.shared[0].id : ""
  subnet_app_id     = local._use_remote ? local._platform["subnet_ids"][local._app_subnet_name] : local._use_id ? "${var.existing_vnet_id}/subnets/${local._app_subnet_name}" : local._use_manual ? data.azurerm_subnet.app[0].id : ""
  subnet_pe_id      = local._use_remote ? local._platform["subnet_ids"][local._pe_subnet_name] : local._use_id ? "${var.existing_vnet_id}/subnets/${local._pe_subnet_name}" : local._use_manual ? data.azurerm_subnet.pe[0].id : ""
  subnet_data_id    = local._use_remote ? local._platform["subnet_ids"][local._data_subnet_name] : local._use_id ? "${var.existing_vnet_id}/subnets/${local._data_subnet_name}" : local._use_manual ? data.azurerm_subnet.data[0].id : ""

  # Platform shared resources (auto-wired when remote state configured)
  platform_kv_id  = var.platform_state_sa != "" ? try(local._platform["keyvault_id"], "") : ""
  platform_kv_uri = var.platform_state_sa != "" ? try(local._platform["keyvault_uri"], "") : ""
  platform_law_id = var.platform_state_sa != "" ? try(local._platform["log_analytics_workspace_id"], "") : ""
  platform_rg     = var.platform_state_sa != "" ? try(local._platform["resource_group_name"], "") : ""
  shared_asp_id   = var.platform_state_sa != "" ? try(local._platform["shared_app_service_plan_id"], null) : null
}

# Loud, early failure when no wiring mode is configured.
# Without this, the user gets cryptic 'parsing empty string' errors
# from downstream resources that try to use local.vnet_id.
resource "terraform_data" "vnet_wiring_validation" {
  lifecycle {
    precondition {
      condition     = local._use_remote || local._use_id || local._use_manual
      error_message = "WIRING ERROR: this production stack requires a shared VNet but none is configured. Pick one mode in envs/prod.tfvars: (A) set platform_state_sa+rg+key for AethronOps platform-baseline auto-wiring, (B) set existing_vnet_id + existing_subnet_app_name with full Azure Resource IDs, or (C) set brownfield_lookup=true + existing_vnet_name + existing_vnet_rg for name-based lookup. See README.md for details."
    }
  }
}


# Existing resource — brownfield mode
# Option 1: provide var.existing_nat_gateway_id directly (recommended)
# Option 2: enable var.brownfield_lookup + configure name/rg
data "azurerm_nat_gateway" "nat_gateway" {
  count               = var.existing_nat_gateway_id == "" && var.brownfield_lookup ? 1 : 0
  name                = var.existing_nat_gateway_name
  resource_group_name = var.existing_nat_gateway_rg
}

locals {
  nat_gateway_id = var.existing_nat_gateway_id != "" ? var.existing_nat_gateway_id : try(data.azurerm_nat_gateway.nat_gateway[0].id, "")
}

# Existing resource — brownfield mode
# Option 1: provide var.existing_network_security_group_id directly (recommended)
# Option 2: enable var.brownfield_lookup + configure name/rg
data "azurerm_network_security_group" "network_security_group" {
  count               = var.existing_network_security_group_id == "" && var.brownfield_lookup ? 1 : 0
  name                = var.existing_network_security_group_name
  resource_group_name = var.existing_network_security_group_rg
}

locals {
  network_security_group_id = var.existing_network_security_group_id != "" ? var.existing_network_security_group_id : try(data.azurerm_network_security_group.network_security_group[0].id, "")
}

# Existing resource — brownfield mode (no data source available)
# Provide var.existing_redis_cache_id from the platform-baseline outputs
locals {
  redis_cache_id = var.existing_redis_cache_id
}

# Existing private DNS zone — brownfield mode (centralized Hub)
# Priority: 1) remote state  2) manual var  3) data source lookup
data "azurerm_private_dns_zone" "private_dns_zone_kv" {
  count               = var.existing_private_dns_zone_kv_id == "" && !local._use_remote && var.brownfield_lookup ? 1 : 0
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = var.existing_private_dns_zone_kv_rg != "" ? var.existing_private_dns_zone_kv_rg : var.existing_vnet_rg
}

locals {
  private_dns_zone_kv_id = local._use_remote ? try(local._platform["dns_zone_kv_id"], "") : var.existing_private_dns_zone_kv_id != "" ? var.existing_private_dns_zone_kv_id : try(data.azurerm_private_dns_zone.private_dns_zone_kv[0].id, "")
}

# Existing private DNS zone — brownfield mode (centralized Hub)
# Priority: 1) remote state  2) manual var  3) data source lookup
data "azurerm_private_dns_zone" "private_dns_zone_storage" {
  count               = var.existing_private_dns_zone_storage_id == "" && !local._use_remote && var.brownfield_lookup ? 1 : 0
  name                = "privatelink.blob.core.windows.net"
  resource_group_name = var.existing_private_dns_zone_storage_rg != "" ? var.existing_private_dns_zone_storage_rg : var.existing_vnet_rg
}

locals {
  private_dns_zone_storage_id = local._use_remote ? try(local._platform["dns_zone_storage_id"], "") : var.existing_private_dns_zone_storage_id != "" ? var.existing_private_dns_zone_storage_id : try(data.azurerm_private_dns_zone.private_dns_zone_storage[0].id, "")
}

# Existing private DNS zone — brownfield mode (centralized Hub)
# Priority: 1) remote state  2) manual var  3) data source lookup
data "azurerm_private_dns_zone" "private_dns_zone_psql" {
  count               = var.existing_private_dns_zone_psql_id == "" && !local._use_remote && var.brownfield_lookup ? 1 : 0
  name                = "privatelink.postgres.database.azure.com"
  resource_group_name = var.existing_private_dns_zone_psql_rg != "" ? var.existing_private_dns_zone_psql_rg : var.existing_vnet_rg
}

locals {
  private_dns_zone_psql_id = local._use_remote ? try(local._platform["dns_zone_psql_id"], "") : var.existing_private_dns_zone_psql_id != "" ? var.existing_private_dns_zone_psql_id : try(data.azurerm_private_dns_zone.private_dns_zone_psql[0].id, "")
}

# Greenfield fallback — created only when no brownfield DNS zone is provided
# Required: DB bricks with delegated_subnet_id need a DNS zone (not optional)
resource "azurerm_private_dns_zone" "private_dns_zone_psql_greenfield" {
  count               = local.private_dns_zone_psql_id == "" ? 1 : 0
  name                = "privatelink.postgres.database.azure.com"
  resource_group_name = local.resource_group_name
  tags                = local.common_tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "private_dns_zone_psql_link" {
  count                 = local.private_dns_zone_psql_id == "" ? 1 : 0
  name                  = "vnet-link-psql"
  resource_group_name   = local.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.private_dns_zone_psql_greenfield[0].name
  virtual_network_id    = local.vnet_id
}

locals {
  effective_private_dns_zone_psql_id = local.private_dns_zone_psql_id != "" ? local.private_dns_zone_psql_id : try(azurerm_private_dns_zone.private_dns_zone_psql_greenfield[0].id, null)
}

# Existing private DNS zone — brownfield mode (centralized Hub)
# Priority: 1) remote state  2) manual var  3) data source lookup
data "azurerm_private_dns_zone" "private_dns_zone_redis" {
  count               = var.existing_private_dns_zone_redis_id == "" && !local._use_remote && var.brownfield_lookup ? 1 : 0
  name                = "privatelink.redis.cache.windows.net"
  resource_group_name = var.existing_private_dns_zone_redis_rg != "" ? var.existing_private_dns_zone_redis_rg : var.existing_vnet_rg
}

locals {
  private_dns_zone_redis_id = local._use_remote ? try(local._platform["dns_zone_redis_id"], "") : var.existing_private_dns_zone_redis_id != "" ? var.existing_private_dns_zone_redis_id : try(data.azurerm_private_dns_zone.private_dns_zone_redis[0].id, "")
}

# Existing resource — brownfield mode (no data source available)
# Provide var.existing_private_endpoint_redis_id from the platform-baseline outputs
locals {
  private_endpoint_redis_id = var.existing_private_endpoint_redis_id
}
