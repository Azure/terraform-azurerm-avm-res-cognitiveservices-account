# Upgrade a Cognitive Services account

[Account module](../README.md) | [From v0.14.0](#upgrading-from-v0140-to-the-azapi-only-module) | [Private endpoints](#migration-guide-for-private-endpoint-users) | [Deployments and policies](#migration-guide-for-deployments-and-rai-policies) | [Archived OpenAI module](#migrating-from-terraform-azurerm-openai)

## Upgrading from v0.14.0 to the AzAPI-only module

Version 0.14.0 was the last release to require AzureRM. Pin it while preparing
the upgrade. Version 0.15.0 uses AzAPI even though the Registry address ends in
`/azurerm`. You can still use AzureRM for unrelated resources. Fixes target
the latest release under the [AVM support policy](https://azure.github.io/Azure-Verified-Modules/spec/SNFR12/).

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

## Migration guide for private endpoint users

**From v0.10.x or earlier to v0.11.0 or later:** AzureRM stored DNS zone groups
inside the endpoint. AzAPI manages them separately. Skip this step if
`private_endpoints_manage_dns_zone_group = false` or the groups already have
their own state addresses.

For each existing module-managed group, add a root import block. Replace the
module address, endpoint key and group ARM ID with the values from your
deployment. Do not use a DNS zone ID or import a group managed by Azure Policy.

```hcl
import {
  to = module.cognitive_service.azapi_resource.private_dns_zone_groups["pe_endpoint"]
  id = "/subscriptions/<subscription-id>/resourceGroups/<resource-group>/providers/Microsoft.Network/privateEndpoints/<endpoint-name>/privateDnsZoneGroups/<group-name>"
}
```

Check that the upgrade plan imports the group without replacing the endpoint.
Apply the reviewed plan, remove the temporary import blocks and verify a clean plan.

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
