# terraform-azurerm-avm-res-cognitiveservices-account

This module manages Azure Cognitive Services accounts, deployments, RAI policies, project connections and account extensions with AzAPI. New configurations need Terraform 1.11 or later and Azure/azapi 2.12 or later within major version 2. The Registry suffix `/azurerm` does not require the AzureRM provider.

**Breaking release planned for v0.15.0:** v0.14.0 is the last planned release with an AzureRM dependency. Pin `version = "0.14.0"` while preparing the transition. After the AzAPI-only release, fixes and features will target the latest release in accordance with [AVM support policy](https://azure.github.io/Azure-Verified-Modules/spec/SNFR12/). No parallel AzureRM maintenance branch is planned. A caller can still use AzureRM for unrelated resources.

## Upgrading from v0.14.0 to the AzAPI-only module

This is a breaking input change. Keep the existing module address, account kind, names, map keys and provider scope. First back up the state securely and record `terraform state list`. Keep the old provider configuration available during the handoff if required by the existing state. The runnable examples are for disposable environments, not upgrade configurations.

Remove deprecated `multiplier` and `randomization_factor` fields from account, deployment and RAI policy retry inputs. Use `error_message_regex`, `interval_seconds` and `max_interval_seconds`. Private endpoints retain their provisioning-state retry when no override is supplied.

### Diagnostics and encryption

Replace `log_categories` with `logs` entries using `category`, `log_groups` with `logs` entries using `category_group`, and `metric_categories` with `metrics` entries using `category`. Supply at least one log or metric per setting. The previous implicit collection of all logs and metrics must now be explicit:

```hcl
diagnostic_settings = {
  monitor = {
    workspace_resource_id = var.workspace_id
    logs                  = [{ category_group = "allLogs" }]
    metrics               = [{ category = "AllMetrics" }]
  }
}
```

The identity running Terraform needs `Microsoft.Insights/diagnosticSettingsCategories/read` on the account when configuring diagnostics. Choose either log categories or log groups in each setting. The module explicitly disables unselected entries returned by Azure.

Replace `customer_managed_key.key_vault_resource_id`, `key_name` and `key_version` with `key_vault_key_uri`. Use the exact current versioned URI for the first upgrade, even if the old module looked up the latest key for you. Azure OpenAI requires `https://<vault-host>/keys/<name>/<version>`. When rotating a key, update the URI and verify the new version on the account before retiring the old one. Use the full vault or Managed HSM host for your cloud. Replace `user_assigned_identity.resource_id` inside the key object with `user_assigned_identity.client_id` and continue to assign the identity's resource ID separately:

```hcl
customer_managed_key = {
  key_vault_key_uri      = var.key_uri
  user_assigned_identity = { client_id = var.identity_client_id }
}
managed_identities = {
  user_assigned_resource_ids = [var.identity_resource_id]
}
```

Preserve any other assigned identities. Grant the identity get, wrap and unwrap permissions before provisioning. For an existing authorized system identity, omit `user_assigned_identity` and set `managed_identities.system_assigned = true`. `is_hsm_key` selects the legacy HSM output shape only. The account now owns `properties.encryption`; do not ignore that path during migration. Do not remove the key input to attempt a switch to platform-managed encryption.

### State handoff

| Existing address relative to the account module | Handoff |
| --- | --- |
| `azapi_resource.this[0]` or `azapi_resource.ai_service[0]` | Unchanged, including deployment, RAI policy and connection module addresses. |
| `azurerm_monitor_diagnostic_setting.this["monitor"]` | Moved to `azapi_resource.diagnostic_settings["monitor"]` for each existing key. |
| `azurerm_role_assignment.this["reader"]` | Moved to `azapi_resource.role_assignments["reader"]`. Existing UUIDs are retained; `name` applies on creation only. For account assignments, `skip_service_principal_aad_check = true` defaults the principal type to `ServicePrincipal` unless you specify `principal_type`. |
| `azurerm_management_lock.this[0]` | Moved to `azapi_resource.lock[0]`, retaining the previous default name and notes. |
| `module.private_endpoint_interfaces` | Moved to `module.avm_interfaces`, including generated private endpoint assignment UUIDs. |
| `azurerm_cognitive_account_customer_managed_key.this[0]` | Forgotten with `destroy = false`. There is no separate ARM resource to import. Never destroy the old binding to migrate it. |
| `azapi_update_resource.ai_service_hsm_key[0]` and `terraform_data.ai_service_hsm_key_trigger[0]` | Retired. Removing the update resource does not delete the account or reset Azure properties. Confirm the same key is configured inline. |

Run `terraform init -upgrade`, then inspect `terraform plan -out=upgrade.tfplan` in an isolated non-production environment. Verify moves, unchanged role UUIDs, diagnostic destinations, encryption key and identity, account ID and project connections. Stop on any unexpected deletion, replacement, change of encryption or loss of logging. Do not use `terraform state mv` across provider types. Only after review, apply the saved plan, verify Azure readback, then require `terraform plan -detailed-exitcode` to return 0. Remove the legacy provider only when no state still needs it. Mocked tests do not establish a no-replacement upgrade against applied Azure state.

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

Each entry also accepts nullable `schema_validation_enabled`: null retains the
child's category/authentication-derived schema default, while explicit true or
false overrides AzAPI request-body validation. Module input validation still
applies. Connection names retain their existing replacement behavior.
For opt-in retention of an existing name, consume
[`modules/project-connection-name-preserving`](modules/project-connection-name-preserving)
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

For the three legacy root resource addresses below, the module now plans to forget the old binding instead of deleting the live object. This is not an automatic move. Terraform can still plan a conflicting create at the new address. **Do not apply a forget/create plan.** The two intermediate addresses are not protected and require explicit moves before upgrading.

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

This PowerShell snippet prints moves for the specified module instance only. Set the prefix to its exact address, including any instance keys. Inspect the output against your inventory and add it to the caller; the snippet does not change state.

```pwsh
$account = 'module.cognitive_service'
$prefix = [regex]::Escape($account)
$addresses = terraform state list
if ($LASTEXITCODE -ne 0) { throw 'Cannot list Terraform state.' }
foreach ($address in $addresses) {
  if ($address -cmatch ('^' + $prefix + '\.(?:azapi_resource\.cognitive_deployment|azurerm_cognitive_deployment\.this|module\.deployment\.azapi_resource\.this)\[(?<k>".*")\]$')) {
    "moved {`n  from = $address`n  to   = ${account}.module.deployment[$($Matches.k)].azapi_resource.this`n}"
  } elseif ($address -cmatch ('^' + $prefix + '\.(?:azapi_resource\.rai_policy|module\.rai_policy\.azapi_resource\.this)\[(?<k>".*")\]$')) {
    "moved {`n  from = $address`n  to   = ${account}.module.rai_policy[$($Matches.k)].azapi_resource.this`n}"
  }
}
```

Moves from `azurerm_cognitive_deployment.this` rely on the AzAPI provider's cross-type state move. Do not use `terraform state mv` between different resource types. Keep the moves in your configuration until every workspace has migrated.

### Option 2: Import after the module forgot the old addresses

If an earlier apply failed with `Resource already exists`, run `terraform state list` again. Only import live objects missing from both old and new addresses. Use the exact instance keys and resource names for those objects:

```hcl
locals {
  account_id = "/subscriptions/<subscription-id>/resourceGroups/<resource-group>/providers/Microsoft.CognitiveServices/accounts/<account-name>"
}

import {
  for_each = local.cognitive_deployments # The same map passed to cognitive_deployments
  to       = module.cognitive_service.module.deployment[each.key].azapi_resource.this
  id       = "${local.account_id}/deployments/${each.value.name}?api-version=2026-05-01"
}

import {
  for_each = local.rai_policies # The same map passed to rai_policies
  to       = module.cognitive_service.module.rai_policy[each.key].azapi_resource.this
  id       = "${local.account_id}/raiPolicies/${each.value.name}?api-version=2024-10-01"
}
```

Every key must already exist in Azure, so add new deployments in a separate apply. Match the API versions to any overrides. Remove the import blocks after the import succeeds.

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
