moved {
  from = azurerm_ai_services.this
  to   = azapi_resource.ai_service
}

resource "azapi_resource" "ai_service" {
  count = var.kind == "AIServices" ? 1 : 0

  location  = var.location
  name      = var.name
  parent_id = var.parent_id
  type      = var.resource_types.cognitiveservices_accounts
  body = { for k, v in {
    kind = "AIServices"
    sku = {
      name = var.sku_name
    }
    properties = merge(
      {
        agentHostingConfigurations = length(var.agent_hosting_configurations) > 0 ? [for c in var.agent_hosting_configurations : {
          name                                = c.name
          hostingType                         = c.hosting_type
          clusterResourceId                   = c.cluster_resource_id
          hostingManagementIdentityResourceId = c.hosting_management_identity_resource_id
          storageAccountResourceId            = c.storage_account_resource_id
          workloadIdentityResourceId          = c.workload_identity_resource_id
        }] : null
        amlWorkspace = var.aml_workspace != null ? {
          resourceId       = var.aml_workspace.resource_id
          identityClientId = var.aml_workspace.identity_client_id
        } : null
        networkInjections = var.network_injections != null ? [{
          subnetArmId                = var.network_injections.subnet_id
          scenario                   = var.network_injections.scenario
          useMicrosoftManagedNetwork = var.network_injections.microsoft_managed_network_enabled
        }] : null
        raiMonitorConfig = var.rai_monitor_config != null ? {
          adxStorageResourceId = var.rai_monitor_config.adx_storage_resource_id
          identityClientId     = var.rai_monitor_config.identity_client_id
        } : null
      },
      { for k, v in {
        encryption                    = local.encryption
        allowProjectManagement        = var.allow_project_management
        allowedFqdnList               = try(length(var.fqdns) > 0 ? var.fqdns : null, null)
        associatedProjects            = var.associated_projects
        customSubDomainName           = var.custom_subdomain_name
        defaultProject                = var.default_project
        disableLocalAuth              = try(!var.local_auth_enabled, false)
        dynamicThrottlingEnabled      = var.dynamic_throttling_enabled == false ? null : var.dynamic_throttling_enabled
        publicNetworkAccess           = var.public_network_access_enabled ? "Enabled" : "Disabled"
        restrictOutboundNetworkAccess = var.outbound_network_access_restricted == true
        networkAcls = try({ for k, v in try({
          defaultAction = var.network_acls.default_action
          ipRules = try([for ip_rule in var.network_acls.ip_rules : {
            value = ip_rule
          }], null)
          virtualNetworkRules = try([for rule in var.network_acls.virtual_network_rules : {
            id                               = rule.subnet_id
            ignoreMissingVnetServiceEndpoint = rule.ignore_missing_vnet_service_endpoint == true
          }], null)
          bypass = var.network_acls.bypass
        }, null) : k => v if v != null }, null)
        userOwnedStorage = try([for storage in var.storage : {
          resourceId       = storage.storage_account_id
          identityClientId = storage.identity_client_id
        }], null)
      } : k => v if v != null }
    )
  } : k => v if v != null }
  ignore_body_changes       = length(var.ignore_body_changes.cognitiveservices_accounts) > 0 ? var.ignore_body_changes.cognitiveservices_accounts : null
  response_export_values    = ["properties.endpoint"]
  retry                     = var.retry
  schema_validation_enabled = false
  tags                      = var.tags

  dynamic "identity" {
    for_each = module.avm_interfaces.managed_identities_azapi[*]

    content {
      type         = identity.value.type
      identity_ids = identity.value.identity_ids
    }
  }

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
      condition     = var.customer_managed_key == null ? true : var.customer_managed_key.user_assigned_identity == null ? var.managed_identities.system_assigned : length(var.managed_identities.user_assigned_resource_ids) > 0
      error_message = "Assign the encryption identity through managed_identities before using a customer-managed key."
    }
    ignore_changes = [
      body.properties.apiProperties,
      body.properties.apiProperties.qnaAzureSearchEndpointKey,
    ]
  }
}

resource "time_sleep" "wait_ai_service_creation" {
  count = var.kind == "AIServices" ? 1 : 0

  create_duration = "10s"

  depends_on = [
    azapi_resource.ai_service
  ]
}

data "azapi_resource_action" "ai_service_account_keys" {
  count = var.kind == "AIServices" && coalesce(var.local_auth_enabled, true) ? 1 : 0

  action                           = "listKeys"
  resource_id                      = azapi_resource.ai_service[0].id
  type                             = azapi_resource.ai_service[0].type
  response_export_values           = []
  sensitive_response_export_values = ["key1", "key2"]

  depends_on = [
    time_sleep.wait_ai_service_creation,
  ]
}
