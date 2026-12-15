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
  version = "0.2.0"
}

# This is required for resource modules
resource "azapi_resource" "resource_group" {
  location               = "eastus"
  name                   = "avm-res-cognitiveservices-account-${module.naming.resource_group.name_unique}"
  parent_id              = data.azapi_client_config.this.subscription_resource_id
  type                   = "Microsoft.Resources/resourceGroups@2025-04-01"
  body                   = {}
  response_export_values = []
}

module "test" {
  source = "../../"

  kind             = "FormRecognizer"
  location         = azapi_resource.resource_group.location
  name             = "AI-Document-Intelligence-${module.naming.cognitive_account.name_unique}"
  parent_id        = azapi_resource.resource_group.id
  sku_name         = "S0"
  enable_telemetry = var.enable_telemetry
}
