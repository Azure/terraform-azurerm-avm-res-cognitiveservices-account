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
  location               = "westus"
  name                   = "avm-res-aiservice-${module.naming.resource_group.name_unique}"
  parent_id              = data.azapi_client_config.this.subscription_resource_id
  type                   = "Microsoft.Resources/resourceGroups@2025-04-01"
  body                   = {}
  response_export_values = []
}

resource "random_string" "suffix" {
  length  = 15
  numeric = false
  special = false
  upper   = false
}

resource "azapi_resource" "identity" {
  location               = azapi_resource.resource_group.location
  name                   = "uai-aiservice"
  parent_id              = azapi_resource.resource_group.id
  type                   = "Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31"
  body                   = {}
  response_export_values = ["properties.clientId", "properties.principalId"]
}

resource "azapi_resource" "application_insights" {
  location  = azapi_resource.resource_group.location
  name      = "appInsights-${module.naming.application_insights.name_unique}"
  parent_id = azapi_resource.resource_group.id
  type      = "Microsoft.Insights/components@2020-02-02"
  body = {
    kind       = "web"
    properties = { Application_Type = "web" }
  }
  response_export_values = []
}

resource "azapi_resource" "vault" {
  location  = azapi_resource.resource_group.location
  name      = "kv2${random_string.suffix.result}"
  parent_id = azapi_resource.resource_group.id
  type      = "Microsoft.KeyVault/vaults@2024-11-01"
  body = {
    properties = {
      tenantId                = data.azapi_client_config.this.tenant_id
      sku                     = { family = "A", name = "standard" }
      enablePurgeProtection   = true
      enableRbacAuthorization = false
      accessPolicies          = []
    }
  }
  response_export_values = []

  lifecycle {
    # The vault requires this list at creation. Azure ML then manages the workspace policy.
    ignore_changes = [body.properties.accessPolicies]
  }
}

resource "azapi_resource" "storage" {
  location  = azapi_resource.resource_group.location
  name      = "sa${random_string.suffix.result}"
  parent_id = azapi_resource.resource_group.id
  type      = "Microsoft.Storage/storageAccounts@2024-01-01"
  body = {
    kind = "StorageV2"
    sku  = { name = "Standard_GRS" }
    properties = {
      allowBlobPublicAccess    = false
      minimumTlsVersion        = "TLS1_2"
      supportsHttpsTrafficOnly = true
    }
  }
  response_export_values = []
}

resource "azapi_resource" "workspace" {
  location  = azapi_resource.resource_group.location
  name      = "AMLW-${module.naming.machine_learning_workspace.name_unique}"
  parent_id = azapi_resource.resource_group.id
  type      = "Microsoft.MachineLearningServices/workspaces@2025-06-01"
  body = {
    properties = {
      applicationInsights = azapi_resource.application_insights.id
      keyVault            = azapi_resource.vault.id
      storageAccount      = azapi_resource.storage.id
    }
  }
  # Azure ML normalizes provider namespace casing on linked resource IDs.
  ignore_casing          = true
  response_export_values = []

  identity {
    type = "SystemAssigned"
  }
}

resource "azapi_update_resource" "allow_ai_managed_vnet_preview" {
  resource_id = "/subscriptions/${data.azapi_client_config.this.subscription_id}/providers/Microsoft.Features/featureProviders/Microsoft.CognitiveServices/subscriptionFeatureRegistrations/AI.ManagedVnetPreview"
  type        = "Microsoft.Features/featureProviders/subscriptionFeatureRegistrations@2021-07-01"
  body = {
    properties = {}
  }
  response_export_values = []
}

module "test" {
  source = "../../"

  kind      = "AIServices"
  location  = azapi_resource.resource_group.location
  name      = "AIService-${module.naming.cognitive_account.name_unique}"
  parent_id = azapi_resource.resource_group.id
  sku_name  = "S0"
  aml_workspace = {
    resource_id        = azapi_resource.workspace.id
    identity_client_id = azapi_resource.identity.output.properties.clientId
  }
  enable_telemetry   = var.enable_telemetry
  local_auth_enabled = true
  managed_identities = {
    system_assigned            = false
    user_assigned_resource_ids = toset([azapi_resource.identity.id])
  }

  depends_on = [
    azapi_update_resource.allow_ai_managed_vnet_preview,
  ]
}
