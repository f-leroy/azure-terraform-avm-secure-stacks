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

output "app_insights_id" {
  description = "Resource ID Application Insights"
  value       = module.application_insights.resource_id
}

output "container_app_environment_id" {
  description = "Container App Environment resource ID"
  value       = module.container_app_environment.resource_id
}

output "container_app_id" {
  description = "Container App resource ID"
  value       = module.container_app.resource_id
}

output "cosmosdb_account_id" {
  description = "Cosmos DB account resource ID"
  value       = module.cosmosdb_account.resource_id
}

output "cosmosdb_endpoint" {
  description = "Cosmos DB account endpoint"
  value       = try(module.cosmosdb_account.resource.endpoint, "")
  sensitive   = true
}

output "storage_account_id" {
  description = "Storage Account resource ID"
  value       = module.storage_account.resource_id
}

output "storage_account_primary_endpoint" {
  description = "Storage Account primary endpoint"
  value       = try(module.storage_account.resource.primary_blob_endpoint, "")
  sensitive   = true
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
