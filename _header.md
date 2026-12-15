# terraform-azurerm-avm-res-cognitiveservices-account

This Terraform module is designed to manage Azure Cognitive Services. It provides a comprehensive set of variables and resources to configure and deploy Cognitive Services in Azure.

## Project connections (preview)

For a runnable Terraform configuration using the connection child, see
[`examples/project-connection`](examples/project-connection). It always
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
ID instead, avoiding a dependency cycle. See the [submodule documentation](modules/project-connection/README.md)
for the exact preview contract and runtime prerequisites. Existing account,
deployment and RAI-policy addresses and defaults are unchanged.

Through the parent, supply `category`, `auth_type`, `metadata` and
`credentials_version` per `project_connections` entry. Supply ephemeral secrets
separately in `project_connection_credentials` keyed by the same entry key;
increment the matching `credentials_version` on rotation. Non-APIM entries omit
`audience` and `models`. See the child's authentication table for exact ARM
credential fields and service-specific limitations.

`resource_types.cognitiveservices_accounts` retains the account API default
`2025-06-01`; the matching `ignore_body_changes` list defaults to empty and adds
no ignores. Both account variants share these controls; the existing HSM
encryption updater shares the API control only because its provider resource does
not support `ignore_body_changes`. Matching controls for existing private endpoints,
DNS zone groups, private endpoint role assignments and locks retain the exact API
defaults from the pinned interfaces module and add no ignores by default. Existing
static lifecycle ignores are preserved. These controls do not retrofit the
deployment or RAI-policy interfaces or create any additional resources.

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

## Deployment capacity and quota

`cognitive_deployments[*].scale.capacity` is the requested capacity, not an upper bound. The module does not automatically lower capacity when quota is insufficient. Request the required quota before deployment, or explicitly choose a lower initial capacity and increase it after quota approval.

If a calling configuration already obtains available quota, it can calculate `capacity = min(desired_capacity, available_capacity)` before passing it to this module. The caller must account for the model, version, region, SKU and other deployments sharing that quota. A quota lookup is not a reservation: concurrent deployments can consume it before apply. Do not silently substitute zero or a default capacity when a quota lookup fails.

## Private endpoint interface compatibility

Private endpoints now honor `role_assignments[*].name`, `lock.notes`, `subresource_name`, and `ip_configurations[*].member_name`. Existing generated endpoint, NIC, connection and role assignment names are unchanged when these fields are omitted or null. Omitted or null lock notes are not sent to Azure; explicit notes, including an empty string, are preserved. The subresource still defaults to `account` and the IP configuration member to `default`. Per-endpoint tags remain independent of the account's tags.

Review the plan if these fields were previously supplied but ignored: an explicit role assignment name replaces that assignment when it differs from its generated UUID. A non-default subresource changes connection/IP group IDs and generated endpoint, NIC and connection names; changing the endpoint name replaces the endpoint and its child resources. Lock notes and IP member names are now sent to ARM. `skip_service_principal_aad_check` remains an AzureRM compatibility flag with no AzAPI effect; it neither sends an ARM property nor infers `principal_type`.

When a DNS zone group contains multiple zones, each config uses a deterministic name derived from the full zone resource ID to avoid duplicate child names. Empty and single-zone groups retain their existing config names. Existing DNS zone group bodies remain protected by the migration-related `ignore_changes`; this fix does not reconcile DNS membership changes for groups already in state.

## Child resource tags

Deployments and RAI policies accept per-item `tags` through `cognitive_deployments` and `rai_policies`, or `tags` when using their submodules directly. Omitted or null tags retain provider defaults and do not inherit account tags. Previously ignored supplied tags now update the child's tags; an empty map explicitly selects no tags. These bindings do not change resource names, addresses or API versions and add no replacement triggers.

## Telemetry migration compatibility

The root and its deployment and RAI policy submodules no longer require the ModTM provider. When enabled, telemetry now uses an empty subscription-scoped Azure deployment and requires `Microsoft.Resources/deployments/read`, `Microsoft.Resources/deployments/write`, and `Microsoft.Resources/deployments/delete` permissions at the active subscription. Set `enable_telemetry = false` to disable these deployments; the parent forwards this setting and its `location` to both submodules.

Direct deployment or RAI policy submodule callers must supply `location` when telemetry is enabled. Previously deployed telemetry state is forgotten with `destroy = false`; Terraform can still require the old providers for the first initialization of an existing state. Business resource addresses and API versions are unchanged.

The private-endpoint example now uses published AVM Virtual Network `0.23.0` instead of legacy `Azure/vnet` `5.0.1`, which still required ModTM. Its VNet and subnet resource addresses differ: use fresh disposable example infrastructure or review and explicitly migrate existing example state before applying. This does not change networking owned by callers of the Cognitive Services module.

> [!IMPORTANT]
> As the overall AVM framework is not GA (generally available) yet - the CI framework and test automation is not fully functional and implemented across all supported languages yet - breaking changes are expected, and additional customer feedback is yet to be gathered and incorporated. Hence, modules **MUST NOT** be published at version `1.0.0` or higher at this time.
>
> All module **MUST** be published as a pre-release version (e.g., `0.1.0`, `0.1.1`, `0.2.0`, etc.) until the AVM framework becomes GA.
>
> However, it is important to note that this **DOES NOT** mean that the modules cannot be consumed and utilized. They **CAN** be leveraged in all types of environments (dev, test, prod etc.). Consumers can treat them just like any other IaC module and raise issues or feature requests against them as they learn from the usage of the module. Consumers should also read the release notes for each version, if considering updating to a more recent version of a module to see if there are any considerations or breaking changes etc.

## Migration Guide for Private Endpoint Users

> [!WARNING]
> **Breaking Change for Private Endpoint Users (v0.10.x → v0.11.0+)**
>
> If you are using `private_endpoints` with `private_endpoints_manage_dns_zone_group = true`, upgrading from v0.10.x or earlier requires an import operation to prevent resource recreation.
>
> The module has migrated from `azurerm_private_endpoint` to `azapi_resource` for better control and retry logic. DNS zone groups that were previously embedded now need to be imported as separate resources.
>
> **Required Steps:**
>
> 1. Before upgrading the module version, add an import block for each private endpoint's DNS zone group:
>
> ```hcl
> import {
>   to = module.your_module_name.azapi_resource.private_dns_zone_groups["your_pe_key"]
>   id = "${module.your_module_name.private_endpoints["your_pe_key"].id}/privateDnsZoneGroups/default"
> }
> ```
>
> 2. Run: `terraform plan -generate-config-out=generated.tf`
> 3. Run: `terraform apply`
> 4. Once imported successfully, remove the import block
>
> **Example:**
>
> ```hcl
> # Uncomment when upgrading from v0.10.x to import existing DNS zone groups
> import {
>   to = module.cognitive_service.azapi_resource.private_dns_zone_groups["pe_endpoint"]
>   id = "${module.cognitive_service.private_endpoints["pe_endpoint"].id}/privateDnsZoneGroups/default"
> }
> ```
>
> If you have `private_endpoints_manage_dns_zone_group = false`, no action is required.

## Migration guide for deployments and RAI policies

Version 0.11.1 moved deployments and RAI policies from root-level resources into keyed submodules. Terraform cannot move resource instance keys into module instance keys generically, so callers with older state must declare one move per instance.

The module protects state it cannot migrate. When your state still contains a root-level deployment or policy address, the module forgets it instead of destroying it. Terraform then plans to create the same object at the new address. AzAPI checks for an existing object before creating one, so that apply fails with `Resource already exists` and leaves the Azure object running. Use one of the options below to adopt it at the new address.

Check `terraform state list` for these addresses:

| Address in state | Written by |
|---|---|
| `module.<name>.azapi_resource.cognitive_deployment["<key>"]` | v0.11.0 and earlier |
| `module.<name>.azapi_resource.rai_policy["<key>"]` | v0.11.0 and earlier |
| `module.<name>.azurerm_cognitive_deployment.this["<key>"]` | Earlier AzureRM-based versions |
| `module.<name>.module.deployment.azapi_resource.this["<key>"]` | v0.11.1 or v0.12.0, after a refresh-only or targeted apply |
| `module.<name>.module.rai_policy.azapi_resource.this["<key>"]` | v0.11.1 or v0.12.0, after a refresh-only or targeted apply |

The current addresses are `module.<name>.module.deployment["<key>"].azapi_resource.this` and `module.<name>.module.rai_policy["<key>"].azapi_resource.this`. If your state only contains these, no action is needed.

### Option 1: Move state before upgrading (recommended)

Back up your state using your backend's supported mechanism. Then add one `moved` block per instance to your calling configuration:

```hcl
moved {
  from = module.cognitive_service.azapi_resource.cognitive_deployment["gpt-4o"]
  to   = module.cognitive_service.module.deployment["gpt-4o"].azapi_resource.this
}

moved {
  from = module.cognitive_service.azapi_resource.rai_policy["policy0"]
  to   = module.cognitive_service.module.rai_policy["policy0"].azapi_resource.this
}
```

This PowerShell snippet prints the required blocks for every address in the table above, including instance keys on the calling module:

```pwsh
terraform state list | ForEach-Object {
  if ($_ -match '^(?<m>.+)\.(?:azapi_resource\.cognitive_deployment|azurerm_cognitive_deployment\.this|module\.deployment\.azapi_resource\.this)\[(?<k>"[^"]+")\]$') {
    "moved {`n  from = $_`n  to   = $($Matches.m).module.deployment[$($Matches.k)].azapi_resource.this`n}"
  } elseif ($_ -match '^(?<m>.+)\.(?:azapi_resource\.rai_policy|module\.rai_policy\.azapi_resource\.this)\[(?<k>"[^"]+")\]$') {
    "moved {`n  from = $_`n  to   = $($Matches.m).module.rai_policy[$($Matches.k)].azapi_resource.this`n}"
  }
}
```

Moves from `azurerm_cognitive_deployment.this` rely on the AzAPI provider's cross-type state move. Do not use `terraform state mv` between different resource types. Keep the moves in your configuration until every workspace has migrated.

### Option 2: Import after the module forgot the old addresses

If you already applied an upgrade and it failed with `Resource already exists`, Terraform no longer tracks those objects. Import them at the new addresses with one block per resource type:

```hcl
locals {
  account_id = "/subscriptions/<subscription-id>/resourceGroups/<resource-group>/providers/Microsoft.CognitiveServices/accounts/<account-name>"
}

import {
  for_each = local.cognitive_deployments # The same map passed to cognitive_deployments
  to       = module.cognitive_service.module.deployment[each.key].azapi_resource.this
  id       = "${local.account_id}/deployments/${each.value.name}?api-version=2025-06-01"
}

import {
  for_each = local.rai_policies # The same map passed to rai_policies
  to       = module.cognitive_service.module.rai_policy[each.key].azapi_resource.this
  id       = "${local.account_id}/raiPolicies/${each.value.name}?api-version=2024-10-01"
}
```

Import requires Terraform 1.7 or later. Every key must already exist in Azure, so add new deployments in a separate apply. Remove the import blocks after the import succeeds.

This option does not apply to the intermediate `module.deployment.azapi_resource.this["<key>"]` and `module.rai_policy.azapi_resource.this["<key>"]` addresses. Terraform still plans to destroy those, so use Option 1 for them.

### Review the upgrade plan

- Stop if the plan destroys or replaces any deployment or policy.
- Stop if the plan forgets a deployment or policy and creates it again. Add the moves from Option 1 first.
- After the migration, run a second plan. It must show no deployment or policy changes.

Removing a key from `cognitive_deployments` or `rai_policies` in the same apply as an upgrade from old state leaves that object in Azure, no longer managed. Delete it separately if you no longer need it. Test the upgrade on a non-production workspace before rolling it out to production.

## Migrating from terraform-azurerm-openai

Migration from the archived [Azure/terraform-azurerm-openai](https://github.com/Azure/terraform-azurerm-openai) module is not a drop-in module source change. Resource addresses, provider types, inputs and generated defaults differ.

Inventory the existing state and Azure resource IDs before changing configuration. Preserve the existing account name, location, SKU, custom subdomain, identity, network restrictions and tags, including any tags generated by the old module. For deployments, map the old `deployment` entries to `cognitive_deployments`, preserving each deployment name and its actual model and scale settings:

| Old input | New input |
|---|---|
| `deployment[*].model_format` | `cognitive_deployments[*].model.format` |
| `deployment[*].model_name` | `cognitive_deployments[*].model.name` |
| `deployment[*].model_version` | `cognitive_deployments[*].model.version` |
| `deployment[*].scale_type` | `cognitive_deployments[*].scale.type` |
| `deployment[*].capacity` | `cognitive_deployments[*].scale.capacity` |

Supply the existing resource group's full ARM ID as `parent_id` and set `kind = "OpenAI"`. Explicitly configure the current `name` and `custom_subdomain_name`; the old module's randomly generated defaults are not regenerated with the same values.

The old account address is `module.openai.azurerm_cognitive_account.this`; the new account address is `module.cognitive_service.azapi_resource.this[0]`. Old deployment addresses are `module.openai.azurerm_cognitive_deployment.this["<key>"]`; new ones are `module.cognitive_service.module.deployment["<key>"].azapi_resource.this`. The deployment and RAI policy moves above cover addresses written by earlier versions of this module only. They do not establish a migration from `module.openai`.

Use a provider-supported declarative move only after verifying support for the exact resource types and provider versions. Otherwise, plan a controlled state handoff: remove the old address from management without destroying Azure resources, then import the same resource ID at the new address. Never apply a plan that destroys the old resource to create the new one. Do not keep both addresses managing the same Azure object.

Migrate private endpoints, DNS zone groups, diagnostic settings, role assignments, locks and customer-managed keys separately if present. In particular, do not destroy an old CMK resource during the handoff, since its deletion can change account encryption. Keep the old provider available until the old state has been migrated. Test the complete handoff on disposable infrastructure first, and require a subsequent no-change plan. This guidance is not a tested automated migration for every historical module version.
