mock_provider "azapi" {
  mock_resource "azapi_resource" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.CognitiveServices/accounts/foundry/projects/research/connections/knowledge-search"
    }
  }
  mock_data "azapi_client_config" {
    defaults = {
      subscription_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
    }
  }
}

variables {
  name             = "knowledge-search"
  parent_id        = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.CognitiveServices/accounts/foundry/projects/research"
  target           = "https://examplesearch.search.windows.net"
  category         = "CognitiveSearch"
  auth_type        = "AAD"
  enable_telemetry = false
}

run "search_defaults" {
  command = apply
  assert {
    condition = (
      azapi_resource.this.schema_validation_enabled &&
      azapi_resource.this.body.properties.authType == "AAD" &&
      azapi_resource.this.body.properties.metadata.ApiType == "Azure" &&
      !contains(keys(azapi_resource.this.body.properties), "credentials") &&
      !contains(keys(azapi_resource.this.body.properties), "isSharedToAll") &&
      output.name == var.name &&
      output.resource_id == azapi_resource.this.id
    )
    error_message = "Search must retain the ordinary child's body, schema default and scalar outputs."
  }
}

run "name_change_retains_name_and_id" {
  command = plan
  variables {
    name = "renamed-search"
  }
  assert {
    condition     = output.name == run.search_defaults.name && output.resource_id == run.search_defaults.resource_id
    error_message = "An ignored name-only edit must retain both the existing name and resource ID."
  }
}

run "body_change_remains_managed" {
  command = plan
  variables {
    name   = "renamed-search"
    target = "https://retargeted.search.windows.net"
  }
  assert {
    condition = (
      output.name == run.search_defaults.name &&
      azapi_resource.this.body.properties.target == var.target
    )
    error_message = "Only name is ignored; body changes must remain planned."
  }
}

run "schema_false" {
  command = apply
  variables {
    schema_validation_enabled = false
  }
  assert {
    condition     = !azapi_resource.this.schema_validation_enabled
    error_message = "Explicit false must disable the Search/AAD schema default."
  }
}

run "schema_null" {
  command = apply
  variables {
    schema_validation_enabled = null
  }
  assert {
    condition     = azapi_resource.this.schema_validation_enabled
    error_message = "Null must restore the category/authentication-derived schema default."
  }
}

run "preview_schema_default" {
  command = apply
  variables {
    category  = "ApiManagement"
    auth_type = "ProjectManagedIdentity"
    audience  = "api://gateway"
    target    = "https://gateway.example.com/ai/v1"
    models    = { chat = { model_name = "gpt-4.1" } }
  }
  assert {
    condition = (
      !azapi_resource.this.schema_validation_enabled &&
      output.model_references["chat"] == "${output.name}/chat" &&
      azapi_resource.this.body.properties.metadata.deploymentInPath == "false"
    )
    error_message = "The APIM default and model references must use the retained connection name."
  }
}

run "search_schema_true" {
  command = apply
  variables {
    schema_validation_enabled = true
  }
  assert {
    condition     = azapi_resource.this.schema_validation_enabled
    error_message = "Explicit true must enable request-body schema validation for a supported combination."
  }
}

run "unknown_category_schema_default" {
  command = apply
  variables {
    category = "FutureService"
  }
  assert {
    condition     = !azapi_resource.this.schema_validation_enabled && azapi_resource.this.body.properties.category == "FutureService"
    error_message = "An unknown category must retain the ordinary child's disabled schema default."
  }
}

run "control_overrides" {
  command = plan
  variables {
    resource_types = {
      cognitiveservices_accounts_projects_connections = "Microsoft.CognitiveServices/accounts/projects/connections@2025-07-01-preview"
    }
    retry               = { error_message_regex = ["RequestConflict"], interval_seconds = 3, max_interval_seconds = 9 }
    timeouts            = { create = "20m", read = "2m", update = "25m", delete = "15m" }
    ignore_body_changes = { cognitiveservices_accounts_projects_connections = ["properties.metadata"] }
  }
  assert {
    condition = (
      azapi_resource.this.type == var.resource_types.cognitiveservices_accounts_projects_connections &&
      azapi_resource.this.retry.interval_seconds == 3 &&
      azapi_resource.this.timeouts.create == "20m" &&
      azapi_resource.this.timeouts.read == "2m" &&
      azapi_resource.this.timeouts.update == "25m" &&
      azapi_resource.this.timeouts.delete == "15m"
    )
    error_message = "Name preservation must retain the ordinary API, retry, timeout and body-ignore controls."
  }
}

run "reject_invalid_name_with_schema_disabled" {
  command = plan
  variables {
    name                      = "invalid/name"
    schema_validation_enabled = false
  }
  expect_failures = [var.name]
}

run "telemetry_enabled" {
  command = apply
  variables {
    enable_telemetry = true
    location         = "westus3"
  }
  assert {
    condition = (
      length(azapi_resource.telemetry) == 1 &&
      startswith(azapi_resource.telemetry[0].name, "${jsondecode(file("metadata.json")).telemetryIdPrefix}.") &&
      azapi_resource.telemetry[0].location == var.location
    )
    error_message = "The sibling must use its own metadata-backed telemetry and forward the opt-out."
  }
}
