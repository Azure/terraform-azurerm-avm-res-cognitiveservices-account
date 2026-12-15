resource "azapi_resource" "this" {
  name      = var.name
  parent_id = var.parent_id
  type      = var.resource_types.cognitiveservices_accounts_deployments
  body = {
    properties = { for k, v in {
      dynamicThrottlingEnabled = var.dynamic_throttling_enabled
      model = {
        format  = var.model.format
        name    = var.model.name
        version = var.model.version
      }
      modelProviderData = var.model_provider_data == null ? null : {
        organizationName = var.model_provider_data.organization_name
        countryCode      = var.model_provider_data.country_code
        industry         = var.model_provider_data.industry
      }
      raiPolicyName           = var.rai_policy_name
      spilloverDeploymentName = var.spillover_deployment_name
      versionUpgradeOption    = var.version_upgrade_option
    } : k => v if v != null }
    sku = { for k, v in {
      name     = var.scale.type
      capacity = var.scale.capacity
      family   = var.scale.family
      size     = var.scale.size
      tier     = var.scale.tier
    } : k => v if v != null }
  }
  ignore_body_changes       = length(var.ignore_body_changes.cognitiveservices_accounts_deployments) > 0 ? var.ignore_body_changes.cognitiveservices_accounts_deployments : null
  locks                     = var.lock_id != null ? [var.lock_id] : null
  response_export_values    = []
  retry                     = var.retry
  schema_validation_enabled = false
  tags                      = var.tags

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
      schema_validation_enabled,
    ]
  }
}
