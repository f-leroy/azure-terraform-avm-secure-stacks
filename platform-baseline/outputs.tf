# ============================================================
# AETHRONOPS v3 — OUTPUTS
# ============================================================

output "resource_group_id" {
  description = "Main resource group ID"
  value       = local.resource_group_id
}

output "resource_group_name" {
  description = "Main resource group name"
  value       = local.resource_group_name
}

output "vnet_id" {
  description = "Virtual Network ID"
  value       = module.virtual_network[0].resource_id
}

output "key_vault_id" {
  description = "Key Vault ID"
  value       = local.key_vault_id
}

output "key_vault_uri" {
  description = "Key Vault URI"
  value       = local.key_vault_uri
}

output "log_analytics_id" {
  description = "Log Analytics Workspace ID"
  value       = local.log_analytics_id
}

output "redis_cache_id" {
  description = "Redis Cache resource ID"
  value       = var.enable_shared_redis ? module.redis_cache[0].resource_id : ""
}

output "managed_identity_id" {
  description = "Managed Identity resource ID"
  value       = module.managed_identity.resource_id
}

output "managed_identity_client_id" {
  description = "Managed Identity client ID"
  value       = try(module.managed_identity.resource.client_id, "")
  sensitive   = true
}

output "backup_vault_id" {
  description = "Backup Vault resource ID"
  value       = module.backup_vault.resource_id
}

output "nsg_app_id" {
  description = "Network Security Group resource ID (network-security-group-app)"
  value       = module.network_security_group_app.resource_id
}

output "nsg_pe_id" {
  description = "Network Security Group resource ID (network-security-group-pe)"
  value       = module.network_security_group_pe.resource_id
}

output "nsg_data_id" {
  description = "Network Security Group resource ID (network-security-group-data)"
  value       = module.network_security_group_data.resource_id
}

output "nat_gateway_id" {
  description = "NAT Gateway resource ID"
  value       = var.enable_nat_gateway ? module.nat_gateway[0].resource_id : ""
}

# ──────────────────────────────────────────────────────────
# PLATFORM-BASELINE OUTPUTS — Shared IDs for app stacks
# Used by saas-starters via terraform_remote_state
# ──────────────────────────────────────────────────────────

output "vnet_name" {
  description = "Name of the shared VNet"
  value       = module.virtual_network[0].name
}

output "subnet_ids" {
  description = "Map of subnet name to resource ID"
  value       = { for k, v in module.virtual_network[0].subnets : k => v.resource_id }
}

output "keyvault_id" {
  description = "Key Vault resource ID"
  value       = local.key_vault_id
}

output "keyvault_uri" {
  description = "Key Vault URI for secret references"
  value       = local.key_vault_uri
}

output "log_analytics_workspace_id" {
  description = "Log Analytics Workspace ID for centralized logging"
  value       = local.log_analytics_id
}

output "managed_identity_principal_id" {
  description = "Platform Managed Identity principal ID"
  value       = module.managed_identity.principal_id
}

output "dns_zone_kv_id" {
  description = "Private DNS Zone ID for kv"
  value       = module.private_dns_zone_kv.resource_id
}

output "dns_zone_blob_id" {
  description = "Private DNS Zone ID for blob"
  value       = module.private_dns_zone_blob.resource_id
}

output "dns_zone_psql_id" {
  description = "Private DNS Zone ID for psql"
  value       = module.private_dns_zone_psql.resource_id
}

output "dns_zone_redis_id" {
  description = "Private DNS Zone ID for redis"
  value       = var.enable_shared_redis ? module.private_dns_zone_redis[0].resource_id : ""
}

output "dns_zone_mysql_id" {
  description = "Private DNS Zone ID for mysql"
  value       = module.private_dns_zone_mysql.resource_id
}

output "dns_zone_sql_id" {
  description = "Private DNS Zone ID for sql"
  value       = module.private_dns_zone_sql.resource_id
}

output "dns_zone_cosmos_id" {
  description = "Private DNS Zone ID for cosmos"
  value       = module.private_dns_zone_cosmos.resource_id
}

output "dns_zone_acr_id" {
  description = "Private DNS Zone ID for acr"
  value       = module.private_dns_zone_acr.resource_id
}

output "dns_zone_mongo_id" {
  description = "Private DNS Zone ID for mongo"
  value       = module.private_dns_zone_mongo.resource_id
}

output "redis_cache_name" {
  description = "Redis Cache name for app connection strings"
  value       = var.enable_shared_redis ? module.redis_cache[0].name : ""
}
