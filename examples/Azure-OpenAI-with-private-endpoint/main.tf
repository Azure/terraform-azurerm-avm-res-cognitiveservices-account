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

module "vnet" {
  source  = "Azure/avm-res-network-virtualnetwork/azurerm"
  version = "0.23.0"

  location         = azapi_resource.resource_group.location
  parent_id        = azapi_resource.resource_group.id
  address_space    = ["10.52.0.0/16"]
  enable_telemetry = var.enable_telemetry
  name             = "vnet"
  subnets = {
    openai = {
      address_prefix    = "10.52.0.0/24"
      name              = "openai"
      service_endpoints = ["Microsoft.CognitiveServices"]
    }
    app = {
      address_prefix    = "10.52.1.0/24"
      name              = "app"
      service_endpoints = ["Microsoft.CognitiveServices"]
    }
  }
}

resource "azapi_resource" "zone" {
  location               = "global"
  name                   = "privatelink.openai.azure.com"
  parent_id              = azapi_resource.resource_group.id
  type                   = "Microsoft.Network/privateDnsZones@2024-06-01"
  body                   = {}
  response_export_values = []
  # The link DELETE can finish before the zone stops reporting the child.
  retry = {
    error_message_regex  = ["Cannot delete resource while nested resources exist"]
    interval_seconds     = 5
    max_interval_seconds = 30
  }
}

resource "azapi_resource" "link" {
  location  = "global"
  name      = "openai-private-dns-zone"
  parent_id = azapi_resource.zone.id
  type      = "Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01"
  body = {
    properties = {
      registrationEnabled = false
      virtualNetwork      = { id = module.vnet.resource_id }
    }
  }
  response_export_values = []
}

module "test" {
  source = "../../"

  kind      = "OpenAI"
  location  = azapi_resource.resource_group.location
  name      = "OpenAI-${module.naming.cognitive_account.name_unique}"
  parent_id = azapi_resource.resource_group.id
  sku_name  = "S0"
  cognitive_deployments = {
    "gpt-4.1-mini" = {
      name = "gpt-4.1-mini"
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
  network_acls = {
    default_action = "Deny"
    virtual_network_rules = toset([{
      subnet_id = module.vnet.subnets["openai"].resource_id
    }])
  }
  private_endpoints = {
    pe_endpoint = {
      name                            = "pe_endpoint"
      private_dns_zone_resource_ids   = toset([azapi_resource.zone.id])
      private_service_connection_name = "pe_endpoint_connection"
      subnet_resource_id              = module.vnet.subnets["openai"].resource_id
    }
  }
}

# ============================================================================
# MIGRATION IMPORT BLOCK (for upgrading from v0.10.2 to newer versions)
# ============================================================================
# Uncomment this block when upgrading from v0.10.2 (or earlier) to import
# existing DNS zone groups that were previously embedded in azurerm_private_endpoint
#
# After uncommenting, run: terraform plan -generate-config-out=generated.tf
# Then run: terraform apply
#
# Once imported successfully, you can comment this block out again or remove it.
# ============================================================================

#import {
#  to = module.test.azapi_resource.private_dns_zone_groups["pe_endpoint"]
#  id = "${module.test.private_endpoints["pe_endpoint"].id}/privateDnsZoneGroups/default"
#}
