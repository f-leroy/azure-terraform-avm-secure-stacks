# ============================================================
# AETHRONOPS v3 — GENERATED TERRAFORM
# Pattern  : platform-baseline / production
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

provider "random" {}

resource "random_string" "storage_suffix" {
  length  = 4
  special = false
  upper   = false
}

data "azurerm_client_config" "current" {}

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
    stack_type      = "platform-baseline"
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
  effective_vnet_id   = var.existing_vnet_id != "" ? var.existing_vnet_id : module.virtual_network[0].resource_id
}

locals {
  # Unified VNet/subnet references (greenfield mode)
  vnet_id       = module.virtual_network[0].resource_id
  subnet_app_id = module.virtual_network[0].subnets["snet-app-001"].resource_id
  subnet_pe_id  = module.virtual_network[0].subnets["snet-pe"].resource_id
}
