# Data source to read existing private endpoints (if they exist)
# This helps preserve the existing network interface name during migration
data "azapi_resource" "existing_private_endpoints" {
  for_each = var.private_endpoints

  name                   = each.value.name != null ? each.value.name : "pep-${var.name}"
  parent_id              = local.private_endpoint_parent_ids[each.key]
  type                   = var.resource_types.network_private_endpoints
  ignore_not_found       = true
  response_export_values = ["properties.customNetworkInterfaceName"]

  depends_on = [azapi_resource.this, azapi_resource.ai_service]
}

resource "azapi_resource" "private_endpoints" {
  for_each = var.private_endpoints_manage_dns_zone_group ? module.avm_interfaces.private_endpoints_azapi : {}

  location                = var.private_endpoints[each.key].location != null ? var.private_endpoints[each.key].location : var.location
  name                    = each.value.name
  parent_id               = local.private_endpoint_parent_ids[each.key]
  type                    = var.resource_types.network_private_endpoints
  body                    = each.value.body
  ignore_body_changes     = length(var.ignore_body_changes.network_private_endpoints) > 0 ? var.ignore_body_changes.network_private_endpoints : null
  ignore_missing_property = true
  response_export_values  = []
  retry                   = local.private_endpoint_retry
  tags                    = var.private_endpoints[each.key].tags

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
    ignore_changes = [
      body.properties.customDnsConfigs
    ]
  }
}

resource "azapi_resource" "private_endpoints_unmanaged" {
  for_each = !var.private_endpoints_manage_dns_zone_group ? module.avm_interfaces.private_endpoints_azapi : {}

  location                = var.private_endpoints[each.key].location != null ? var.private_endpoints[each.key].location : var.location
  name                    = each.value.name
  parent_id               = local.private_endpoint_parent_ids[each.key]
  type                    = var.resource_types.network_private_endpoints
  body                    = each.value.body
  ignore_body_changes     = length(var.ignore_body_changes.network_private_endpoints) > 0 ? var.ignore_body_changes.network_private_endpoints : null
  ignore_missing_property = true
  response_export_values  = []
  retry                   = local.private_endpoint_retry
  tags                    = var.private_endpoints[each.key].tags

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
    ignore_changes = [
      body.properties.customDnsConfigs
    ]
  }
}

resource "azapi_resource" "private_dns_zone_groups" {
  for_each = local.private_dns_zone_groups_azapi

  name                   = each.value.name
  parent_id              = azapi_resource.private_endpoints[each.key].id
  type                   = var.resource_types.network_private_endpoints_private_dns_zone_groups
  body                   = each.value.body
  ignore_body_changes    = length(var.ignore_body_changes.network_private_endpoints_private_dns_zone_groups) > 0 ? var.ignore_body_changes.network_private_endpoints_private_dns_zone_groups : null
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
    # During migration, DNS zone groups may already exist as embedded blocks
    # Ignore differences to allow smooth migration
    ignore_changes = [
      body.properties.privateDnsZoneConfigs
    ]
  }
}

moved {
  from = azurerm_private_endpoint.this
  to   = azapi_resource.private_endpoints
}

moved {
  from = azurerm_private_endpoint.this_unmanaged_dns_zone_groups
  to   = azapi_resource.private_endpoints_unmanaged
}

resource "azapi_resource" "private_endpoint_role_assignments" {
  for_each = module.avm_interfaces.role_assignments_private_endpoint_azapi

  name                   = each.value.name
  parent_id              = var.private_endpoints_manage_dns_zone_group ? azapi_resource.private_endpoints[each.value.pe_key].id : azapi_resource.private_endpoints_unmanaged[each.value.pe_key].id
  type                   = var.resource_types.authorization_role_assignments
  body                   = each.value.body
  ignore_body_changes    = length(var.ignore_body_changes.authorization_role_assignments) > 0 ? var.ignore_body_changes.authorization_role_assignments : null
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
}

resource "azapi_resource" "private_endpoint_locks" {
  for_each = module.avm_interfaces.lock_private_endpoint_azapi

  name      = each.value.name
  parent_id = var.private_endpoints_manage_dns_zone_group ? azapi_resource.private_endpoints[each.value.pe_key].id : azapi_resource.private_endpoints_unmanaged[each.value.pe_key].id
  type      = var.resource_types.authorization_locks
  body = merge(each.value.body, {
    properties = merge(
      {
        for property, value in each.value.body.properties : property => value
        if property != "notes" || value != null
      },
      var.private_endpoints[each.value.pe_key].lock.notes == null ? {} : {
        notes = var.private_endpoints[each.value.pe_key].lock.notes
      }
    )
  })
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

  depends_on = [
    azapi_resource.private_dns_zone_groups,
    azapi_resource.private_endpoint_role_assignments
  ]
}
