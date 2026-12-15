locals {
  key = module.avm_interfaces.customer_managed_key_azapi_v2
  encryption = var.customer_managed_key == null ? null : {
    keySource = "Microsoft.KeyVault"
    # A URI known only at apply may resolve to a versionless key. Omit absent ARM fields.
    keyVaultProperties = { for name, value in {
      keyVaultUri      = local.key.key_vault_uri
      keyName          = local.key.key_name
      keyVersion       = local.key.key_version
      identityClientId = local.key.identity_client_id
    } : name => value if value != null }
  }
}

locals {
  # Azure returns disabled entries too. Preserve configured entries and add only missing ones.
  diagnostic_categories = flatten(data.azapi_resource_list.diagnostic_categories[*].output.categories)
  log_categories        = toset([for c in local.diagnostic_categories : c.name if c.category_type == "Logs"])
  log_groups            = toset(flatten([for c in local.diagnostic_categories : coalesce(c.groups, []) if c.category_type == "Logs"]))
  metric_categories     = toset([for c in local.diagnostic_categories : c.name if c.category_type == "Metrics"])
  use_log_groups        = { for k, v in var.diagnostic_settings : k => anytrue([for log in v.logs : log.category_group != null]) }
  diagnostic_settings = { for k, v in var.diagnostic_settings : k => merge(v, {
    logs = concat(tolist(v.logs), [
      for name in setsubtract(local.use_log_groups[k] ? local.log_groups : local.log_categories, [for log in v.logs : log.category_group != null ? log.category_group : log.category]) : {
        category       = local.use_log_groups[k] ? null : name
        category_group = local.use_log_groups[k] ? name : null
        enabled        = false
      }
    ])
    metrics = concat(tolist(v.metrics), [
      for name in setsubtract(local.metric_categories, [for metric in v.metrics : metric.category]) : {
        category = name
        enabled  = false
      }
    ])
  }) }
}

locals {
  resource_group_name    = split("/", var.parent_id)[4]
  sensitive_body_index   = local.sensitive_body_present ? 0 : 1
  sensitive_body_present = nonsensitive(anytrue([for item in local.sensitive_inputs : item != null]))
  sensitive_inputs = [
    var.custom_question_answering_search_service_key,
  ]
}

locals {
  ai_service_custom_subdomain_name = try(azapi_resource.ai_service[0].body.properties.customSubDomainName == null ? "" : azapi_resource.ai_service[0].body.properties.customSubDomainName, "")
  common_resource = {
    id                                 = local.resource_id
    name                               = try(azapi_resource.this[0].name, azapi_resource.ai_service[0].name)
    location                           = try(azapi_resource.this[0].location, azapi_resource.ai_service[0].location)
    resource_group_name                = local.resource_group_name
    sku_name                           = try(azapi_resource.this[0].body.sku.name, azapi_resource.ai_service[0].body.sku.name)
    custom_subdomain_name              = try(azapi_resource.this[0].body.properties.customSubDomainName, local.ai_service_custom_subdomain_name, null)
    customer_managed_key               = local.customer_managed_key
    fqdns                              = try(length(local.fqdns) > 0 ? local.fqdns : null, null)
    identity                           = try(length(local.identity) > 0 ? local.identity : [], [])
    network_acls                       = try(local.network_acls != null ? [local.network_acls] : [], [])
    outbound_network_access_restricted = try(azapi_resource.this[0].body.properties.restrictOutboundNetworkAccess, azapi_resource.ai_service[0].body.properties.restrictOutboundNetworkAccess)
    storage                            = try(length(local.storage) > 0 ? local.storage : [], [])
    tags                               = try(azapi_resource.this[0].tags, azapi_resource.ai_service[0].tags)
    endpoint                           = try(azapi_resource.this[0].output.properties.endpoint, azapi_resource.ai_service[0].output.properties.endpoint, null)
  }
  customer_managed_key = var.customer_managed_key == null ? [] : [merge({
    key_vault_key_id   = var.is_hsm_key ? "" : var.customer_managed_key.key_vault_key_uri
    identity_client_id = local.key.identity_client_id
  }, var.is_hsm_key ? { managed_hsm_key_id = var.customer_managed_key.key_vault_key_uri } : {})]
  fqdns = try(azapi_resource.this[0].body.properties.allowedFqdnList, azapi_resource.ai_service[0].body.properties.allowedFqdnList, [])
  identity = try([{
    type         = azapi_resource.this[0].identity[0].type
    identity_ids = azapi_resource.this[0].identity[0].identity_ids
    principal_id = azapi_resource.this[0].identity[0].principal_id
    tenant_id    = azapi_resource.this[0].identity[0].tenant_id
    }], [{
    type         = try(azapi_resource.ai_service[0].identity[0].type, null)
    identity_ids = try(azapi_resource.ai_service[0].identity[0].identity_ids, null)
    principal_id = azapi_resource.ai_service[0].identity[0].principal_id
    tenant_id    = try(azapi_resource.ai_service[0].identity[0].tenant_id, null)
  }], null)
  ip_rules = try([for rule in azapi_resource.this[0].body.properties.networkAcls.ipRules : rule.value], [])
  network_acls = try({
    default_action = azapi_resource.this[0].body.properties.networkAcls.defaultAction
    ip_rules       = length(local.ip_rules) > 0 ? local.ip_rules : null
    virtual_network_rules = [for rule in azapi_resource.this[0].body.properties.networkAcls.virtualNetworkRules : {
      subnet_id                            = rule.id
      ignore_missing_vnet_service_endpoint = rule.ignoreMissingVnetServiceEndpoint
    }]
    bypass = try(azapi_resource.this[0].body.properties.networkAcls.bypass, "")
    }, {
    default_action = azapi_resource.ai_service[0].body.properties.networkAcls.defaultAction
    ip_rules       = [for rule in azapi_resource.ai_service[0].body.properties.networkAcls.ipRules : rule.value]
    virtual_network_rules = [for rule in azapi_resource.ai_service[0].body.properties.networkAcls.virtualNetworkRules : {
      subnet_id                            = rule.id
      ignore_missing_vnet_service_endpoint = rule.ignoreMissingVnetServiceEndpoint
    }]
    bypass = try(azapi_resource.ai_service[0].body.properties.networkAcls.bypass, "")
  }, null)
  resource_block = merge(local.common_resource, var.kind != "AIServices" ? {
    kind                                        = azapi_resource.this[0].body.kind
    dynamic_throttling_enabled                  = try(azapi_resource.this[0].body.properties.dynamicThrottlingEnabled, null)
    local_auth_enabled                          = try(!azapi_resource.this[0].body.properties.disableLocalAuth, null)
    metrics_advisor_aad_client_id               = try(azapi_resource.this[0].body.properties.apiProperties.aadClientId, null)
    metrics_advisor_aad_tenant_id               = try(azapi_resource.this[0].body.properties.apiProperties.aadTenantId, null)
    metrics_advisor_super_user_name             = try(azapi_resource.this[0].body.properties.apiProperties.superUser, null)
    metrics_advisor_website_name                = try(azapi_resource.this[0].body.properties.apiProperties.websiteName, null)
    public_network_access_enabled               = try(azapi_resource.this[0].body.properties.publicNetworkAccess == "Enabled" ? true : (azapi_resource.this[0].body.properties.publicNetworkAccess == "Disabled" ? false : null), null)
    qna_runtime_endpoint                        = try(azapi_resource.this[0].body.properties.apiProperties.qnaRuntimeEndpoint, null)
    custom_question_answering_search_service_id = try(azapi_resource.this[0].body.properties.apiProperties.qnaAzureSearchEndpointId, null)
    } : {
    local_authentication_enabled = try(!azapi_resource.ai_service[0].body.properties.disableLocalAuth, null)
    public_network_access        = try(azapi_resource.ai_service[0].body.properties.publicNetworkAccess, "Enabled")
  })
  resource_block_sensitive = var.kind != "AIServices" ? {
    custom_question_answering_search_service_key = sensitive(try(azapi_resource.this[0].body.properties.apiProperties.qnaAzureSearchEndpointKey, null))
    primary_access_key                           = sensitive(try(data.azapi_resource_action.account_keys[0].sensitive_output.key1, null))
    secondary_access_key                         = sensitive(try(data.azapi_resource_action.account_keys[0].sensitive_output.key2, null))
    } : {
    primary_access_key   = sensitive(try(data.azapi_resource_action.ai_service_account_keys[0].sensitive_output.key1, null))
    secondary_access_key = sensitive(try(data.azapi_resource_action.ai_service_account_keys[0].sensitive_output.key2, null))
  }
  resource_cognitive_deployment = { for k, v in module.deployment : k => v.resource }
  resource_id                   = try(azapi_resource.this[0].id, azapi_resource.ai_service[0].id)
  storage = try([for s in azapi_resource.this[0].body.properties.userOwnedStorage : {
    storage_account_id = s.resourceId
    identity_client_id = s.identityClientId
    }], [for s in azapi_resource.ai_service[0].body.properties.userOwnedStorage : {
    storage_account_id = s.resourceId
    identity_client_id = s.identityClientId
  }], null)
}

locals {
  private_endpoint_retry = var.retry != null ? var.retry : {
    error_message_regex  = tolist(["Account.*state Accepted"])
    interval_seconds     = null
    max_interval_seconds = null
  }
  private_endpoint_parent_ids = { for k, v in var.private_endpoints : k => (
    can(provider::azapi::parse_resource_id("Microsoft.Resources/resourceGroups", v.resource_group_name)) ? v.resource_group_name :
    coalesce(v.resource_group_name, local.resource_group_name) != local.resource_group_name ? "/subscriptions/${split("/", var.parent_id)[2]}/resourceGroups/${v.resource_group_name}" : var.parent_id
  ) }
  # Determine network interface name: use existing if present, otherwise use variable or let module generate
  private_endpoints_with_nic = { for k, v in var.private_endpoints : k => merge(v, {
    network_interface_name = v.network_interface_name != null ? v.network_interface_name : (
      try(data.azapi_resource.existing_private_endpoints[k].output.properties.customNetworkInterfaceName, null) != null && data.azapi_resource.existing_private_endpoints[k].exists ?
      data.azapi_resource.existing_private_endpoints[k].output.properties.customNetworkInterfaceName :
      null
    )
  }) }
}

locals {
  # Hash the full zone ID to distinguish equal zone names in different resource groups
  # and names that collide when dots are replaced by dashes. Keep single-zone names.
  private_dns_zone_groups_azapi = {
    for k, v in module.avm_interfaces.private_dns_zone_groups_azapi : k => merge(v, {
      body = merge(v.body, {
        properties = merge(v.body.properties, {
          privateDnsZoneConfigs = length(v.body.properties.privateDnsZoneConfigs) > 1 ? [
            for config in v.body.properties.privateDnsZoneConfigs : merge(config, {
              name = "zone-${sha256(config.properties.privateDnsZoneId)}"
            })
          ] : v.body.properties.privateDnsZoneConfigs
        })
      })
    })
  }
}
