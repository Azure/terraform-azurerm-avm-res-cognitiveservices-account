terraform {
  required_version = ">= 1.11, < 2.0"

  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.12"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.5.0, < 4.0.0"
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
  location               = var.location
  name                   = "avm-res-cognitiveservices-account-rai-${module.naming.resource_group.name_unique}"
  parent_id              = data.azapi_client_config.this.subscription_resource_id
  type                   = "Microsoft.Resources/resourceGroups@2025-04-01"
  body                   = {}
  response_export_values = []
}

resource "random_pet" "pet" {}

module "test" {
  source = "../../"

  kind      = "OpenAI"
  location  = azapi_resource.resource_group.location
  name      = "OpenAI-${random_pet.pet.id}"
  parent_id = azapi_resource.resource_group.id
  sku_name  = "S0"
  cognitive_deployments = {
    "gpt-4.1-mini" = {
      name            = "gpt-4.1-mini"
      rai_policy_name = "policy0"
      model = {
        format  = "OpenAI"
        name    = "gpt-4.1-mini"
        version = "2025-04-14"
      }
      scale = {
        type = "Standard"
      }
    }
  }
  enable_telemetry = var.enable_telemetry
  rai_policies = {
    policy1 = {
      name             = "policy0"
      base_policy_name = "Microsoft.Default"
      mode             = "Asynchronous_filter"
      content_filters = [{
        name               = "Hate"
        blocking           = true
        enabled            = true
        severity_threshold = "High"
        source             = "Prompt"
      }]
    }
  }
}
