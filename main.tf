moved {
  from = random_string.default_custom_subdomain_name_suffix
  to   = random_string.default_custom_subdomain_name_suffix[0]
}

resource "random_string" "default_custom_subdomain_name_suffix" {
  count = var.kind != "AIServices" ? 1 : 0

  length  = 5
  special = false
  upper   = false
}

moved {
  from = azurerm_cognitive_account.this
  to   = azurerm_cognitive_account.this[0]
}

moved {
  from = azurerm_cognitive_account.this[0]
  to   = azapi_resource.this[0]
}

resource "azapi_resource" "this" {
  count = var.kind != "AIServices" ? 1 : 0

  location  = var.location
  name      = var.name
  parent_id = var.parent_id
  type      = var.resource_types.cognitiveservices_accounts
  body = { for k, v in {
    kind = var.kind
    sku = {
      name = var.sku_name
    }
    properties = { for k, v in {
      encryption                    = local.encryption
      allowProjectManagement        = var.allow_project_management
      allowedFqdnList               = var.fqdns
      customSubDomainName           = coalesce(var.custom_subdomain_name, "azure-cognitive-${random_string.default_custom_subdomain_name_suffix[0].result}")
      disableLocalAuth              = try(!var.local_auth_enabled, false)
      dynamicThrottlingEnabled      = var.dynamic_throttling_enabled
      publicNetworkAccess           = var.public_network_access_enabled ? "Enabled" : "Disabled"
      restrictOutboundNetworkAccess = var.outbound_network_access_restricted == true
      apiProperties = { for k, v in {
        qnaRuntimeEndpoint       = var.kind == "QnAMaker" && var.qna_runtime_endpoint != null && var.qna_runtime_endpoint != "" ? var.qna_runtime_endpoint : null
        qnaAzureSearchEndpointId = var.kind == "TextAnalytics" && var.custom_question_answering_search_service_id != null ? var.custom_question_answering_search_service_id : null
        aadClientId              = var.metrics_advisor_aad_client_id != null && var.kind == "MetricsAdvisor" ? var.metrics_advisor_aad_client_id : null
        aadTenantId              = var.metrics_advisor_aad_tenant_id != null && var.kind == "MetricsAdvisor" ? var.metrics_advisor_aad_tenant_id : null
        superUser                = var.metrics_advisor_super_user_name != null && var.kind == "MetricsAdvisor" ? var.metrics_advisor_super_user_name : null
        websiteName              = var.metrics_advisor_website_name != null && var.kind == "MetricsAdvisor" ? var.metrics_advisor_website_name : null
        } : k => v if v != null
      }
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
  } : k => v if v != null }
  ignore_body_changes    = length(var.ignore_body_changes.cognitiveservices_accounts) > 0 ? var.ignore_body_changes.cognitiveservices_accounts : null
  response_export_values = ["properties.endpoint"]
  retry                  = var.retry
  # This weird workaround is needed to avoid configuration drift, the Terraform conditional expression `condition ? true_val : false_val` would execute implicitly type conversion, which would cause the `null` value to be converted to an `null` value with object type.
  sensitive_body = [{
    properties = {
      apiProperties = {
        qnaAzureSearchEndpointKey = var.custom_question_answering_search_service_key != null && var.kind == "TextAnalytics" ? var.custom_question_answering_search_service_key : null
      }
    }
    },
    null,
  ][local.sensitive_body_index]
  tags = var.tags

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
    precondition {
      condition     = var.kind == "OpenAI" && var.customer_managed_key != null ? local.key.key_version != null : true
      error_message = "Azure OpenAI requires a versioned customer_managed_key.key_vault_key_uri. Supply the full /keys/<name>/<version> URI."
    }
    precondition {
      condition     = var.kind != "QnAMaker" || (var.qna_runtime_endpoint != null && var.qna_runtime_endpoint != "")
      error_message = "the QnAMaker runtime endpoint `qna_runtime_endpoint` is required when kind is set to `QnAMaker`"
    }
    precondition {
      condition     = var.custom_question_answering_search_service_id == null || var.kind == "TextAnalytics"
      error_message = "the Search Service ID `custom_question_answering_search_service_id` can only be set when kind is set to `TextAnalytics`"
    }
    precondition {
      condition     = var.custom_question_answering_search_service_key == null || var.kind == "TextAnalytics"
      error_message = "the Search Service Key `custom_question_answering_search_service_key` can only be set when kind is set to `TextAnalytics`"
    }
    precondition {
      condition     = var.metrics_advisor_aad_client_id == null || var.kind == "MetricsAdvisor"
      error_message = "metrics_advisor_aad_client_id can only used set when kind is set to `MetricsAdvisor`"
    }
    precondition {
      condition     = var.metrics_advisor_aad_tenant_id == null || var.kind == "MetricsAdvisor"
      error_message = "metrics_advisor_aad_tenant_id can only used set when kind is set to `MetricsAdvisor`"
    }
    precondition {
      condition     = var.metrics_advisor_super_user_name == null || var.kind == "MetricsAdvisor"
      error_message = "metrics_advisor_super_user_name can only used set when kind is set to `MetricsAdvisor`"
    }
    precondition {
      condition     = var.metrics_advisor_website_name == null || var.kind == "MetricsAdvisor"
      error_message = "metrics_advisor_website_name can only used set when kind is set to `MetricsAdvisor`"
    }
  }
}

resource "time_sleep" "wait_account_creation" {
  count = var.kind != "AIServices" ? 1 : 0

  create_duration = "10s"

  depends_on = [
    azapi_resource.this
  ]
}

data "azapi_resource_action" "account_keys" {
  count = var.kind != "AIServices" && coalesce(var.local_auth_enabled, true) ? 1 : 0

  action                           = "listKeys"
  resource_id                      = azapi_resource.this[0].id
  type                             = azapi_resource.this[0].type
  response_export_values           = []
  sensitive_response_export_values = ["key1", "key2"]

  depends_on = [
    time_sleep.wait_account_creation
  ]
}

# The binding owns an account property, not a separate ARM resource.
removed {
  from = azurerm_cognitive_account_customer_managed_key.this

  lifecycle {
    destroy = false
  }
}

# Resource instance keys cannot move into module instance keys generically, so
# un-migrated root-level deployments are forgotten rather than destroyed. Callers
# migrate them with the per-key moves or imports documented in _header.md.
removed {
  from = azapi_resource.cognitive_deployment

  lifecycle {
    destroy = false
  }
}

removed {
  from = azurerm_cognitive_deployment.this

  lifecycle {
    destroy = false
  }
}

module "deployment" {
  source   = "./modules/deployment"
  for_each = var.cognitive_deployments

  model                      = each.value.model
  name                       = each.value.name
  parent_id                  = local.resource_id
  scale                      = each.value.scale
  dynamic_throttling_enabled = each.value.dynamic_throttling_enabled
  enable_telemetry           = var.enable_telemetry
  ignore_body_changes        = var.ignore_body_changes.cognitiveservices_accounts_deployments
  location                   = var.location
  lock_id                    = var.deployment_serialization_enabled ? local.resource_id : null
  model_provider_data        = each.value.model_provider_data
  rai_policy_name            = each.value.rai_policy_name
  resource_types             = var.resource_types.cognitiveservices_accounts_deployments
  retry                      = each.value.retry != null ? each.value.retry : var.retry
  spillover_deployment_name  = each.value.spillover_deployment_name
  tags                       = each.value.tags
  timeouts                   = each.value.timeouts != null ? each.value.timeouts : var.timeouts
  version_upgrade_option     = each.value.version_upgrade_option

  depends_on = [
    module.rai_policy,
  ]
}
