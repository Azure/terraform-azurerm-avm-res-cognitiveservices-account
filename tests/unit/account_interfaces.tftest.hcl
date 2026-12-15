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

run "foundry_account_extensions" {
  command = apply

  variables {
    allow_project_management = true
    custom_subdomain_name    = "foundry"
    managed_identities       = { system_assigned = true }
    network_injections = {
      subnet_id = "${var.parent_id}/providers/Microsoft.Network/virtualNetworks/network/subnets/agents"
      scenario  = "agent"
    }
    diagnostic_settings = {
      monitor = {
        workspace_resource_id = "${var.parent_id}/providers/Microsoft.OperationalInsights/workspaces/logs"
        logs                  = [{ category_group = "allLogs" }]
        metrics               = [{ category = "AllMetrics" }]
      }
    }
    lock = { kind = "CanNotDelete" }
    role_assignments = {
      reader = {
        name                             = "11111111-1111-4111-8111-111111111111"
        principal_id                     = "22222222-2222-4222-8222-222222222222"
        role_definition_id_or_name       = "Reader"
        skip_service_principal_aad_check = true
        description                      = "Read the Foundry account"
      }
    }
    retry    = { error_message_regex = ["Conflict"], interval_seconds = 4 }
    timeouts = { create = "35m" }
  }

  assert {
    condition = (
      output.resource_id == azapi_resource.ai_service[0].id &&
      output.endpoint == "https://foundry.cognitiveservices.azure.com/" &&
      azapi_resource.ai_service[0].body.properties.allowProjectManagement &&
      azapi_resource.ai_service[0].body.properties.networkInjections[0].subnetArmId == var.network_injections.subnet_id &&
      !contains(keys(azapi_resource.ai_service[0].body.properties), "encryption") &&
      output.system_assigned_mi_principal_id == azapi_resource.ai_service[0].identity[0].principal_id &&
      length(data.azapi_resource_action.ai_service_account_keys) == 0
    )
    error_message = "The Foundry account must retain project, network, identity and endpoint behavior without reading access keys."
  }
  assert {
    condition = (
      azapi_resource.diagnostic_settings["monitor"].parent_id == output.resource_id &&
      azapi_resource.diagnostic_settings["monitor"].name == "diag-foundry" &&
      { for log in azapi_resource.diagnostic_settings["monitor"].body.properties.logs : log.categoryGroup => log.enabled } == { allLogs = true, audit = false } &&
      azapi_resource.diagnostic_settings["monitor"].body.properties.metrics[0].category == "AllMetrics" &&
      azapi_resource.diagnostic_settings["monitor"].retry.interval_seconds == 4 &&
      azapi_resource.lock[0].parent_id == output.resource_id &&
      azapi_resource.lock[0].name == "lock-CanNotDelete" &&
      azapi_resource.lock[0].body.properties.level == "CanNotDelete" &&
      azapi_resource.lock[0].timeouts.create == "35m"
    )
    error_message = "Diagnostics and lock must preserve scope, existing default names, payload and inherited controls."
  }
  assert {
    condition = (
      azapi_resource.role_assignments["reader"].parent_id == output.resource_id &&
      azapi_resource.role_assignments["reader"].name == var.role_assignments["reader"].name &&
      azapi_resource.role_assignments["reader"].body.properties.principalId == var.role_assignments["reader"].principal_id &&
      azapi_resource.role_assignments["reader"].body.properties.principalType == "ServicePrincipal" &&
      azapi_resource.role_assignments["reader"].body.properties.description == "Read the Foundry account" &&
      endswith(azapi_resource.role_assignments["reader"].body.properties.roleDefinitionId, "/roleDefinitions/acdd72a7-3385-48ef-bd42-f606fba81ae7")
    )
    error_message = "Resolve ordinary RBAC names at the account scope and preserve the assignment's UUID and principal."
  }
}

run "versioned_hsm_key" {
  command = apply
  variables {
    is_hsm_key = true
    customer_managed_key = {
      key_vault_key_uri      = "https://example.managedhsm.azure.net/keys/account/v1"
      user_assigned_identity = { client_id = "33333333-3333-4333-8333-333333333333" }
    }
    managed_identities = {
      user_assigned_resource_ids = ["${var.parent_id}/providers/Microsoft.ManagedIdentity/userAssignedIdentities/encryption"]
    }
  }
  assert {
    condition = (
      azapi_resource.ai_service[0].body.properties.encryption.keySource == "Microsoft.KeyVault" &&
      azapi_resource.ai_service[0].body.properties.encryption.keyVaultProperties.keyVaultUri == "https://example.managedhsm.azure.net" &&
      azapi_resource.ai_service[0].body.properties.encryption.keyVaultProperties.keyName == "account" &&
      azapi_resource.ai_service[0].body.properties.encryption.keyVaultProperties.keyVersion == "v1" &&
      azapi_resource.ai_service[0].body.properties.encryption.keyVaultProperties.identityClientId == var.customer_managed_key.user_assigned_identity.client_id &&
      output.resource.customer_managed_key[0].managed_hsm_key_id == var.customer_managed_key.key_vault_key_uri
    )
    error_message = "Managed HSM must retain the host, key version, user identity client ID and legacy output."
  }
}

run "versioned_openai_vault_key" {
  command = apply
  variables {
    kind                 = "OpenAI"
    managed_identities   = { system_assigned = true }
    customer_managed_key = { key_vault_key_uri = "https://vault.vault.usgovcloudapi.net/keys/rotate/v2" }
  }
  assert {
    condition = (
      azapi_resource.this[0].body.properties.encryption.keyVaultProperties.keyVaultUri == "https://vault.vault.usgovcloudapi.net" &&
      azapi_resource.this[0].body.properties.encryption.keyVaultProperties.keyVersion == "v2" &&
      !contains(keys(azapi_resource.this[0].body.properties.encryption.keyVaultProperties), "identityClientId") &&
      output.resource.customer_managed_key[0].key_vault_key_id == var.customer_managed_key.key_vault_key_uri &&
      length(data.azapi_resource_action.account_keys) == 0
    )
    error_message = "OpenAI must preserve the key version and sovereign host without requiring a user identity."
  }
}

run "reject_versionless_openai_key" {
  command = plan
  variables {
    kind                 = "OpenAI"
    managed_identities   = { system_assigned = true }
    customer_managed_key = { key_vault_key_uri = "https://vault.vault.azure.net/keys/example" }
  }
  expect_failures = [azapi_resource.this]
}

run "explicit_log_categories" {
  command = apply
  variables {
    diagnostic_settings = {
      monitor = {
        workspace_resource_id = "${var.parent_id}/providers/Microsoft.OperationalInsights/workspaces/logs"
        logs                  = [{ category = "Audit" }]
      }
    }
  }
  assert {
    condition = (
      { for log in azapi_resource.diagnostic_settings["monitor"].body.properties.logs : log.category => log.enabled } == { Audit = true, RequestResponse = false } &&
      !azapi_resource.diagnostic_settings["monitor"].body.properties.metrics[0].enabled
    )
    error_message = "Fill in unselected categories without enabling extra telemetry or sending category groups."
  }
}

run "reject_mixed_log_categories" {
  command = plan
  variables {
    diagnostic_settings = {
      monitor = {
        workspace_resource_id = "${var.parent_id}/providers/Microsoft.OperationalInsights/workspaces/logs"
        logs                  = [{ category_group = "allLogs" }, { category = "Audit" }]
      }
    }
  }
  expect_failures = [azapi_resource.diagnostic_settings]
}

run "reject_missing_identity" {
  command = plan
  variables {
    customer_managed_key = { key_vault_key_uri = "https://vault.vault.azure.net/keys/example" }
  }
  expect_failures = [azapi_resource.ai_service]
}

run "reject_empty_diagnostics" {
  command = plan
  variables {
    diagnostic_settings = {
      monitor = { workspace_resource_id = "${var.parent_id}/providers/Microsoft.OperationalInsights/workspaces/logs" }
    }
  }
  expect_failures = [azapi_resource.diagnostic_settings]
}
