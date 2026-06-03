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

output "app_service_id" {
  description = "App Service resource ID"
  value       = module.app_service.resource_id
  sensitive   = true
}

output "app_insights_id" {
  description = "Resource ID Application Insights"
  value       = module.application_insights.resource_id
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

output "backup_vault_id" {
  description = "Backup Vault resource ID"
  value       = module.backup_vault.resource_id
}

output "sql_server_id" {
  description = "Resource ID of the SQL Server"
  value       = module.sql_database.resource_id
}

output "sql_database_id" {
  description = "Resource ID of the SQL Database (use this for db-admin target_database_id)"
  value       = module.sql_database.resource_databases["primary"].resource_id
  sensitive   = true # Inherits sensitive flag from AVM module
}

output "sql_database_name" {
  description = "Name of the SQL Database (use this for db-admin target_database_name)"
  value       = "sqldb-${var.project_name}"
}

output "app_service_plan_id" {
  description = "App Service Plan resource ID"
  value       = azurerm_service_plan.app_service_plan.id
}
