mock_provider "azapi" {
  mock_resource "azapi_resource" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.CognitiveServices/accounts/foundry"
      output = {
        properties = { endpoint = "https://foundry.cognitiveservices.azure.com/" }
      }
    }
  }
  mock_data "azapi_resource_list" {
    defaults = {
      output = {
        categories = [
          { name = "Audit", category_type = "Logs", groups = ["allLogs", "audit"] },
          { name = "RequestResponse", category_type = "Logs", groups = ["allLogs"] },
          { name = "AllMetrics", category_type = "Metrics", groups = null },
        ]
        results = [{
          id        = "/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Authorization/roleDefinitions/acdd72a7-3385-48ef-bd42-f606fba81ae7"
          role_name = "Reader"
        }]
      }
    }
  }
  mock_data "azapi_client_config" {
    defaults = {
      subscription_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
    }
  }
}

mock_provider "random" {}

mock_provider "time" {}

variables {
  enable_telemetry   = false
  kind               = "AIServices"
  local_auth_enabled = false
  location           = "eastus"
  name               = "foundry"
  parent_id          = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test"
  sku_name           = "S0"
}

run "agent_hosting_configuration" {
  command = apply

  variables {
    resource_types = { cognitiveservices_accounts = "Microsoft.CognitiveServices/accounts@2026-07-15-preview" }
    agent_hosting_configurations = [{
      name                                    = "default"
      cluster_resource_id                     = "${var.parent_id}/providers/Microsoft.ContainerService/managedClusters/aks"
      hosting_management_identity_resource_id = "${var.parent_id}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/hosting"
      storage_account_resource_id             = "${var.parent_id}/providers/Microsoft.Storage/storageAccounts/snapshots"
      workload_identity_resource_id           = "${var.parent_id}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/workload"
    }]
  }

  assert {
    condition = (
      azapi_resource.ai_service[0].type == "Microsoft.CognitiveServices/accounts@2026-07-15-preview" &&
      azapi_resource.ai_service[0].body.properties.agentHostingConfigurations == [{
        name                                = "default"
        hostingType                         = "ManagedCluster"
        clusterResourceId                   = var.agent_hosting_configurations[0].cluster_resource_id
        hostingManagementIdentityResourceId = var.agent_hosting_configurations[0].hosting_management_identity_resource_id
        storageAccountResourceId            = var.agent_hosting_configurations[0].storage_account_resource_id
        workloadIdentityResourceId          = var.agent_hosting_configurations[0].workload_identity_resource_id
      }]
    )
    error_message = "The hosting configuration must be mapped to properties.agentHostingConfigurations with the ManagedCluster default."
  }
}

run "no_agent_hosting_configuration_by_default" {
  command = plan

  assert {
    condition     = azapi_resource.ai_service[0].body.properties.agentHostingConfigurations == null
    error_message = "Without hosting configurations the body must not contain agentHostingConfigurations."
  }
}

run "reject_agent_hosting_without_preview_api" {
  command = plan

  variables {
    agent_hosting_configurations = [{
      name                                    = "default"
      cluster_resource_id                     = "${var.parent_id}/providers/Microsoft.ContainerService/managedClusters/aks"
      hosting_management_identity_resource_id = "${var.parent_id}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/hosting"
      storage_account_resource_id             = "${var.parent_id}/providers/Microsoft.Storage/storageAccounts/snapshots"
      workload_identity_resource_id           = "${var.parent_id}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/workload"
    }]
  }

  expect_failures = [var.agent_hosting_configurations]
}

run "reject_agent_hosting_invalid_cluster_id" {
  command = plan

  variables {
    resource_types = { cognitiveservices_accounts = "Microsoft.CognitiveServices/accounts@2026-07-15-preview" }
    agent_hosting_configurations = [{
      name                                    = "default"
      cluster_resource_id                     = "${var.parent_id}/providers/Microsoft.Storage/storageAccounts/notacluster"
      hosting_management_identity_resource_id = "${var.parent_id}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/hosting"
      storage_account_resource_id             = "${var.parent_id}/providers/Microsoft.Storage/storageAccounts/snapshots"
      workload_identity_resource_id           = "${var.parent_id}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/workload"
    }]
  }

  expect_failures = [var.agent_hosting_configurations]
}

run "reject_agent_hosting_on_other_kinds" {
  command = plan

  variables {
    kind           = "OpenAI"
    resource_types = { cognitiveservices_accounts = "Microsoft.CognitiveServices/accounts@2026-07-15-preview" }
    agent_hosting_configurations = [{
      name                                    = "default"
      cluster_resource_id                     = "${var.parent_id}/providers/Microsoft.ContainerService/managedClusters/aks"
      hosting_management_identity_resource_id = "${var.parent_id}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/hosting"
      storage_account_resource_id             = "${var.parent_id}/providers/Microsoft.Storage/storageAccounts/snapshots"
      workload_identity_resource_id           = "${var.parent_id}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/workload"
    }]
  }

  expect_failures = [var.agent_hosting_configurations]
}
