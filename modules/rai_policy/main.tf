resource "azapi_resource" "this" {
  name      = var.name
  parent_id = var.parent_id
  type      = var.resource_types.cognitiveservices_accounts_rai_policies
  body = {
    properties = {
      basePolicyName = var.base_policy_name
      mode           = var.mode
      contentFilters = try([for c in var.content_filters : {
        blocking          = c.blocking
        enabled           = c.enabled
        name              = c.name
        severityThreshold = c.severity_threshold
        source            = c.source
      }], null)
      customBlocklists = try([for c in var.custom_block_lists : {
        source        = c.source
        blocklistName = c.block_list_name
        blocking      = c.blocking
      }], null)
    }
  }
  ignore_body_changes    = length(var.ignore_body_changes.cognitiveservices_accounts_rai_policies) > 0 ? var.ignore_body_changes.cognitiveservices_accounts_rai_policies : null
  response_export_values = []
  retry                  = var.retry
  tags                   = var.tags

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
