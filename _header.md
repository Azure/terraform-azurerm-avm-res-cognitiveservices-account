# Azure Cognitive Services account

Deploy an Azure OpenAI or other Cognitive Services account with Terraform. Add model deployments, responsible AI policies, private endpoints and project connections as needed.

[Terraform Registry](https://registry.terraform.io/modules/Azure/avm-res-cognitiveservices-account/azurerm/latest) | [Examples](#examples) | [Configuration guide](docs/configuration.md) | [Upgrade guide](docs/upgrade.md) | [Terraform reference](#terraform-reference)

> **Upgrading to v0.15.0?** Back up your state and review the [diagnostics, encryption and state changes](docs/upgrade.md) before applying. The module now uses AzAPI, not AzureRM.

## Quick start

Create an OpenAI account with key-based authentication disabled. Supply an existing resource group's ARM ID, a supported region and a globally unique account name.

```hcl
module "openai" {
  source  = "Azure/avm-res-cognitiveservices-account/azurerm"
  version = "0.15.0"

  name                  = var.account_name
  parent_id             = var.resource_group_id
  location              = var.location
  kind                  = "OpenAI"
  sku_name              = "S0"
  custom_subdomain_name = var.account_name
  local_auth_enabled    = false
}
```

This creates the account, not a model deployment. Check [regional capacity and quota](docs/configuration.md#deployment-capacity-and-quota) before adding models.

## Examples

| Goal | Start here |
| --- | --- |
| Choose a service | [OpenAI](examples/default) · [AI Services](examples/Azure-AI-Service) · [Document Intelligence](examples/Azure-AI-Document-Intelligence) |
| Restrict access | [Microsoft Entra ID](examples/Azure-OpenAI-with-local-auth-disabled) · [Private endpoint](examples/Azure-OpenAI-with-private-endpoint) |
| Manage encryption and content filters | [Customer-managed key](examples/Azure-OpenAI-with-customer_managed_key_encryption) · [Responsible AI policy](examples/rai_policy) |
| Connect an existing project | [Project connection (preview)](examples/project-connection) |

## Terraform reference

Terraform `>= 1.11, < 2.0` · AzAPI `~> 2.12`

[Requirements](#requirements) | [Resources](#resources) | [Required inputs](#required-inputs) | [Optional inputs](#optional-inputs) | [Outputs](#outputs) | [Modules](#modules)
