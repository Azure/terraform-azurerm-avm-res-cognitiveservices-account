output "resource_id" {
  description = "The ARM ID of the connection created by this example."
  value       = module.project_connection.resource_id
}

output "name" {
  description = "The connection name."
  value       = module.project_connection.name
}

output "model_references" {
  description = "Explicit agent model selections keyed by gateway deployment alias. These references do not prove inference readiness."
  value       = module.project_connection.model_references
}

output "name_preserving_connection_name" {
  description = "The retained name of the opt-in lifecycle connection."
  value       = module.name_preserving_connection.name
}

output "name_preserving_connection_resource_id" {
  description = "The ARM ID of the opt-in lifecycle connection."
  value       = module.name_preserving_connection.resource_id
}
