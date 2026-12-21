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
  version = "0.3.0"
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

resource "random_string" "suffix" {
  length  = 5
  numeric = false
  special = false
  upper   = false
}

resource "azapi_resource" "identity" {
  location               = azapi_resource.resource_group.location
  name                   = "uai-zjhe-cog"
  parent_id              = azapi_resource.resource_group.id
  type                   = "Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31"
  body                   = {}
  response_export_values = ["properties.clientId", "properties.principalId"]
}

resource "azapi_resource" "vault" {
  location  = azapi_resource.resource_group.location
  name      = "zjhecogkv${random_string.suffix.result}"
  parent_id = azapi_resource.resource_group.id
  type      = "Microsoft.KeyVault/vaults@2024-11-01"
  body = {
    properties = {
      sku                       = { family = "A", name = "premium" }
      tenantId                  = data.azapi_client_config.this.tenant_id
      enablePurgeProtection     = true
      softDeleteRetentionInDays = 7
      enableRbacAuthorization   = false
      accessPolicies = [{
        objectId    = azapi_resource.identity.output.properties.principalId
        tenantId    = data.azapi_client_config.this.tenant_id
        permissions = { keys = ["get", "wrapKey", "unwrapKey"] }
      }]
    }
  }
  response_export_values = []
}

# ARM supports CreateIfNotExist but not DELETE for keys. The example vault owns cleanup.
resource "azapi_resource_action" "key" {
  method      = "PUT"
  resource_id = "${azapi_resource.vault.id}/keys/generated-certificate"
  type        = "Microsoft.KeyVault/vaults/keys@2024-11-01"
  body = {
    properties = {
      keyOps  = ["unwrapKey", "wrapKey"]
      kty     = "RSA"
      keySize = 2048
      rotationPolicy = {
        attributes = { expiryTime = "P90D" }
        lifetimeActions = [
          { action = { type = "rotate" }, trigger = { timeBeforeExpiry = "P30D" } },
          { action = { type = "notify" }, trigger = { timeBeforeExpiry = "P29D" } },
        ]
      }
    }
  }
  response_export_values = ["properties.keyUriWithVersion"]
}

module "test" {
  source = "../../"

  kind      = "OpenAI"
  location  = azapi_resource.resource_group.location
  name      = "OpenAI-${module.naming.cognitive_account.name_unique}"
  parent_id = azapi_resource.resource_group.id
  sku_name  = "S0"
  customer_managed_key = {
    key_vault_key_uri = azapi_resource_action.key.output.properties.keyUriWithVersion
    user_assigned_identity = {
      client_id = azapi_resource.identity.output.properties.clientId
    }
  }
  enable_telemetry = var.enable_telemetry
  managed_identities = {
    system_assigned            = true
    user_assigned_resource_ids = toset([azapi_resource.identity.id])
  }
}
