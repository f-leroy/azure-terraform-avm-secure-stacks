# ============================================================
# AETHRONOPS v3 — NETWORKING
# Pattern  : container-apps-cosmosdb / production
# Tier     : production
# ============================================================
# DO NOT EDIT MANUALLY — Regenerate via AethronOps
# ============================================================

# ──────────────────────────────────────────────────────────
# BRICK : PRIVATE-ENDPOINT-COSMOS
# Module AVM : Azure/avm-res-network-privateendpoint/azurerm
# Version    : 0.2.0
# The Private Endpoint creates a private network interface in your
# VNet that points to an Azure service (Storage, Key Vault, etc.).
# Traffic between your network and the service NEVER transits
# through the internet -- it stays on the Azure backbone.
# Result: your storage data is only accessible from
# your private network, even though it's in the cloud.
# CAF : NET-4, DATA-2
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/private-link-and-dns-integration-at-scale
# MCSB : NS-2, DP-3
# Ref : https://learn.microsoft.com/security/benchmark/azure/mcsb-network-security#ns-2-secure-cloud-native-services-with-network-controls
# RGPD : ART-32, ART-25
# NIS2 : ART-21-2a, ART-21-2h
# ──────────────────────────────────────────────────────────
module "private_endpoint_cosmos" {
  source  = "Azure/avm-res-network-privateendpoint/azurerm"
  version = "0.2.0"

  name                = trimsuffix(substr("pe-cosmos-${local.name_prefix}", 0, 64), "-")
  location            = var.location
  resource_group_name = local.resource_group_name

  network_interface_name         = "nic-pe-${var.project_name}-cosmos-${var.environment}-${var.region_short}"
  subnet_resource_id             = local.subnet_pe_id
  private_connection_resource_id = module.cosmosdb_account.resource_id
  subresource_names              = ["Sql"]
  private_dns_zone_group_name    = local.private_dns_zone_cosmos_id != "" ? "default" : null
  private_dns_zone_resource_ids  = local.private_dns_zone_cosmos_id != "" ? [local.private_dns_zone_cosmos_id] : []

  tags             = local.common_tags
  enable_telemetry = false
}
