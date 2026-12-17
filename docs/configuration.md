# Configure a Cognitive Services account

[Account module](../README.md) | [Capacity](#deployment-capacity-and-quota) | [Project connections](#project-connections-preview) | [Connection example](#example-use-the-connection-child-through-the-account-module)

## Deployment capacity and quota

`cognitive_deployments[*].scale.capacity` is the requested capacity, not an upper bound. The module does not automatically lower capacity when quota is insufficient. Request the required quota before deployment, or explicitly choose a lower initial capacity and increase it after quota approval.

If a calling configuration already obtains available quota, it can calculate `capacity = min(desired_capacity, available_capacity)` before passing it to this module. The caller must account for the model, version, region, SKU and other deployments sharing that quota. A quota lookup is not a reservation: concurrent deployments can consume it before apply. Do not silently substitute zero or a default capacity when a quota lookup fails.

## Project connections (preview)

For a runnable Terraform configuration using the connection child, see
[`examples/project-connection`](../examples/project-connection). It always
provisions isolated project and gateway prerequisites and passes their actual
values to the child. For existing infrastructure, consume the child directly
and supply its required inputs. The example documents costs, permissions and
cleanup boundaries.

`modules/project-connection` independently manages one
`Microsoft.CognitiveServices/accounts/projects/connections` resource beneath an
existing project. It defaults to a static model catalog through an existing
APIM gateway using `ProjectManagedIdentity`, with each model's format defaulting
to `OpenAI`. Category, authentication type and model format can be overridden.
Other documented ARM categories use service-specific targets and nonsecret
metadata instead of the APIM audience/catalog. Secret credentials use the
child's ephemeral `credentials` input and write-only AzAPI body. It does not create projects, gateways,
routes, policies, identities or authorization, and catalog visibility does not
prove inference readiness.

The optional `project_connections` map composes these children for projects that
already exist in this AIServices account. When another module creates the project
using this account's ID, source the connection submodule directly with that project's
ID instead, avoiding a dependency cycle. See the [submodule documentation](../modules/project-connection/README.md)
for the exact preview contract and runtime prerequisites. Existing account,
deployment and RAI-policy addresses and defaults are unchanged.

Through the parent, supply `category`, `auth_type`, `metadata` and
`credentials_version` per `project_connections` entry. Supply ephemeral secrets
separately in `project_connection_credentials` keyed by the same entry key;
increment the matching `credentials_version` on rotation. Non-APIM entries omit
`audience` and `models`. See the child's authentication table for exact ARM
credential fields and service-specific limitations.

Each entry also accepts nullable `schema_validation_enabled`: null retains the
child's category/authentication-derived schema default, while explicit true or
false overrides AzAPI request-body validation. Module input validation still
applies. Connection names retain their existing replacement behavior.
For opt-in retention of an existing name, consume
[`modules/project-connection-name-preserving`](../modules/project-connection-name-preserving)
directly. That sibling uses static `ignore_changes = [name]` on its single
primary resource; it is not selected through the account collection.

`resource_types.cognitiveservices_accounts` retains the account API default
`2025-06-01`; the matching `ignore_body_changes` list defaults to empty and adds
no ignores. Both account variants share these controls. Account diagnostics,
role assignments, locks, private endpoints and DNS groups have their own controls.
Deployment, RAI policy and project connection overrides are nested by child type.
When composing Foundry, use the ordinary child for Storage and Cosmos DB and the
name-preserving child for an existing Search connection that ignores name drift.
Keep the project's own dependency ordering and RBAC in the composing module.

### Example: use the connection child through the account module

The following consumer configuration uses a local checkout of this repository.
Keep the account module's existing name, inputs and state address when adding
`project_connections`; do not create a second owner for an existing account.
The `research` project must already exist in that account, with an identity
authorized to call the existing gateway.

```hcl
module "cognitive_services" {
  source = "./terraform-azurerm-avm-res-cognitiveservices-account"

  kind               = "AIServices"
  location           = var.location
  name               = var.account_name
  parent_id          = var.resource_group_resource_id
  sku_name           = "S0"
  local_auth_enabled = false

  project_connections = {
    gateway = {
      project_name = "research"
      name         = "enterprise-models"
      audience     = "api://gateway"
      target       = "https://gateway.example.com/ai/v1"
      models = {
        chat = {
          model_name    = "gpt-4.1"
          model_version = "2025-04-14"
        }
      }
    }
  }
}

output "gateway_model_reference" {
  value = module.cognitive_services.project_connection_model_references["gateway"]["chat"]
}
```

The consumer supplies `location`, `account_name` and `resource_group_resource_id`
for its managed account. The output is `enterprise-models/chat`, which an agent
must explicitly select. The parent creates one connection child per map entry
and also exposes `project_connection_resource_ids` keyed by those entries.
The example gateway URL and audience are placeholders: replace them with the
gateway owner's values and verify routes, authorization and inference separately.

This is not a fresh account-and-project deployment example: the account module
does not create projects. If the project is created in the same Terraform graph
using this account's output, call `modules/project-connection` directly with the
project's ARM ID instead of feeding that project back into the account module.
For Registry consumption, pin an actual release that contains the child;
`v0.12.0` does not contain it.
