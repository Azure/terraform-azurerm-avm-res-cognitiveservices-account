terraform {
  required_version = ">= 1.11, < 2.0"

  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.12"
    }
  }
}

data "azapi_client_config" "this" {}

# This ensures we have unique CAF compliant names for our resources.
module "naming" {
  source  = "Azure/avm-utl-naming/azure"
  version = "0.3.0"
}

# This is required for resource modules
resource "azapi_resource" "resource_group" {
  location               = var.location
  name                   = "avm-res-cognitiveservices-account-${module.naming.resource_group.name_unique}"
  parent_id              = data.azapi_client_config.this.subscription_resource_id
  type                   = "Microsoft.Resources/resourceGroups@2025-04-01"
  body                   = {}
  response_export_values = []
}

# This example demonstrates the issue with local_auth_enabled = false
# Issue #130: The module fails when trying to list keys on a service with disabled local auth
module "test_openai" {
  source = "../../"

  # Core configuration
  kind      = "OpenAI"
  location  = azapi_resource.resource_group.location
  name      = "OpenAI-${module.naming.cognitive_account.name_unique}"
  parent_id = azapi_resource.resource_group.id
  sku_name  = "S0"
  # Disable telemetry for testing
  enable_telemetry   = var.enable_telemetry
  local_auth_enabled = false
}

# This tests the specific scenario mentioned in issue #130
# AIServices kind with local_auth_enabled = false
module "test_aiservices" {
  source = "../../"

  # Core configuration - THIS IS THE PROBLEMATIC SCENARIO
  kind      = "AIServices"
  location  = azapi_resource.resource_group.location
  name      = "AIServices-${module.naming.cognitive_account.name_unique}"
  parent_id = azapi_resource.resource_group.id
  sku_name  = "S0"
  # Disable telemetry for testing
  enable_telemetry   = var.enable_telemetry
  local_auth_enabled = false
}
