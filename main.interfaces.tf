moved {
  from = module.private_endpoint_interfaces
  to   = module.avm_interfaces
}

module "avm_interfaces" {
  source  = "Azure/avm-utl-interfaces/azure"
  version = "0.10.1"

  customer_managed_key_v2 = var.customer_managed_key
  diagnostic_settings_v2  = local.diagnostic_settings
  enable_telemetry        = var.enable_telemetry
  location                = var.location
  lock                    = var.lock
  managed_identities      = var.managed_identities
  private_endpoints = { for k, v in local.private_endpoints_with_nic : k => merge(v, {
    subresource_name = coalesce(v.subresource_name, "account")
  }) }
  private_endpoints_manage_dns_zone_group = var.private_endpoints_manage_dns_zone_group
  private_endpoints_scope                 = local.resource_id
  role_assignment_definition_scope        = var.parent_id
  role_assignments = { for key, assignment in var.role_assignments : key => merge(assignment, {
    principal_type = assignment.principal_type == null && assignment.skip_service_principal_aad_check ? "ServicePrincipal" : assignment.principal_type
  }) }
}

data "azapi_resource_list" "diagnostic_categories" {
  count = length(var.diagnostic_settings) > 0 ? 1 : 0

  parent_id = local.resource_id
  type      = var.resource_types.insights_diagnostic_settings_categories
  response_export_values = {
    categories = "value[].{name: name, category_type: properties.categoryType, groups: properties.categoryGroups}"
  }
}

moved {
  from = azurerm_monitor_diagnostic_setting.this
  to   = azapi_resource.diagnostic_settings
}

resource "azapi_resource" "diagnostic_settings" {
  for_each = module.avm_interfaces.diagnostic_settings_azapi_v2

  name                 = coalesce(each.value.name, "diag-${var.name}")
  parent_id            = local.resource_id
  type                 = var.resource_types.insights_diagnostic_settings
  body                 = each.value.body
  ignore_body_changes  = length(var.ignore_body_changes.insights_diagnostic_settings) > 0 ? var.ignore_body_changes.insights_diagnostic_settings : null
  ignore_null_property = true
  list_unique_id_property = {
    "properties.logs"    = local.use_log_groups[each.key] ? "categoryGroup" : "category"
    "properties.metrics" = "category"
  }
  response_export_values = []
  retry                  = var.retry

  dynamic "timeouts" {
    for_each = var.timeouts == null ? [] : [var.timeouts]

    content {
      create = timeouts.value.create
      delete = timeouts.value.delete
      read   = timeouts.value.read
      update = timeouts.value.update
    }
  }

  lifecycle {
    precondition {
      condition     = length(var.diagnostic_settings[each.key].logs) + length(var.diagnostic_settings[each.key].metrics) > 0
      error_message = "Set logs or metrics for each diagnostic setting. Convert legacy log_groups, log_categories and metric_categories before upgrading."
    }
    precondition {
      condition     = !local.use_log_groups[each.key] || alltrue([for log in var.diagnostic_settings[each.key].logs : log.category == null])
      error_message = "Use either log groups or individual log categories within one diagnostic setting, not both."
    }
  }
}

moved {
  from = azurerm_role_assignment.this
  to   = azapi_resource.role_assignments
}

resource "azapi_resource" "role_assignments" {
  for_each = module.avm_interfaces.role_assignments_azapi

  name                   = each.value.name
  parent_id              = local.resource_id
  type                   = var.resource_types.authorization_role_assignments
  body                   = each.value.body
  ignore_body_changes    = length(var.ignore_body_changes.authorization_role_assignments) > 0 ? var.ignore_body_changes.authorization_role_assignments : null
  ignore_casing          = true
  ignore_null_property   = true
  replace_triggers_refs  = ["properties.principalId", "properties.roleDefinitionId", "properties.delegatedManagedIdentityResourceId"]
  response_export_values = []
  retry                  = var.retry

  dynamic "timeouts" {
    for_each = var.timeouts == null ? [] : [var.timeouts]

    content {
      create = timeouts.value.create
      delete = timeouts.value.delete
      read   = timeouts.value.read
      update = timeouts.value.update
    }
  }

  lifecycle {
    # Existing assignments have an AzureRM-generated UUID, not the utility's new UUID.
    ignore_changes = [name]
  }
}

moved {
  from = azurerm_management_lock.this
  to   = azapi_resource.lock
}

resource "azapi_resource" "lock" {
  count = var.lock != null ? 1 : 0

  name      = coalesce(module.avm_interfaces.lock_azapi.name, "lock-${var.lock.kind}")
  parent_id = local.resource_id
  type      = var.resource_types.authorization_locks
  body = {
    properties = merge(module.avm_interfaces.lock_azapi.body.properties, {
      notes = var.lock.notes != null ? var.lock.notes : (var.lock.kind == "CanNotDelete" ? "Cannot delete the resource or its child resources." : "Cannot delete or modify the resource or its child resources.")
    })
  }
  ignore_body_changes    = length(var.ignore_body_changes.authorization_locks) > 0 ? var.ignore_body_changes.authorization_locks : null
  response_export_values = []
  retry                  = var.retry

  dynamic "timeouts" {
    for_each = var.timeouts == null ? [] : [var.timeouts]

    content {
      create = timeouts.value.create
      delete = timeouts.value.delete
      read   = timeouts.value.read
      update = timeouts.value.update
    }
  }

  depends_on = [time_sleep.lock_removal]
}

# Azure may enforce a deleted lock briefly. Wait before deleting anything it protected.
resource "time_sleep" "lock_removal" {
  count = var.lock != null ? 1 : 0

  destroy_duration = "30s"

  depends_on = [
    azapi_resource.ai_service,
    azapi_resource.this,
    azapi_resource.diagnostic_settings,
    azapi_resource.role_assignments,
    azapi_resource.private_dns_zone_groups,
    azapi_resource.private_endpoints,
    azapi_resource.private_endpoints_unmanaged,
    module.deployment,
    module.rai_policy,
    module.project_connection,
  ]
}
