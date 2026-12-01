# Foundry project connection with name preservation

Opt-in lifecycle variant of [`project-connection`](../project-connection).
Creates one `Microsoft.CognitiveServices/accounts/projects/connections` resource
under an existing project. All inputs, body/authentication behavior, controls and
outputs match that sibling. No project, target service, identities or grants are
created. See the sibling documentation for category and credential contracts.

## Name lifecycle

The single `azapi_resource.this` has static
`lifecycle { ignore_changes = [name] }`. The supplied `name` is used at creation;
later name-only configuration changes retain the state name and resource ID.
The `name` and `model_references` outputs use the retained resource name, not the
ignored input. Only `name` is ignored: changes to `parent_id` or other immutable
identity fields can still replace the connection, and body updates remain managed.
Replacement for another reason uses the then-configured name.

This is a source-selection opt-in, not a dynamic lifecycle boolean. The ordinary
`project-connection` child and account `project_connections` collection retain
their existing name-replacement behavior.

The separate sources are intentional: Terraform cannot conditionally toggle
`lifecycle.ignore_changes`, and AVM prohibits selecting primary resources with
`count` or `for_each` inside a submodule. Keeping one uncounted
`azapi_resource.this` in each source preserves the connection's state address
when switching sources at the same module call. See
[why two submodules](../project-connection#why-two-submodules) for the design
constraints and the state-migration risk of switching between counted resources.

```hcl
module "search_connection" {
  source = "./modules/project-connection-name-preserving"

  name                      = "knowledge-search"
  parent_id                 = var.existing_project_resource_id
  category                  = "CognitiveSearch"
  auth_type                 = "AAD"
  target                    = var.search_endpoint
  schema_validation_enabled = false
  enable_telemetry          = false
  metadata = {
    ResourceId = var.search_resource_id
    location   = var.search_location
    ApiVersion = "2024-05-01-preview"
  }
}
```

`schema_validation_enabled = null` retains the ordinary child's category/auth
default; explicit `true` or `false` overrides it. This controls AzAPI request-body
schema validation, not module input validation or Azure service acceptance.
The example deliberately disables it to match the Foundry Search connection
profile. Credentials are sensitive and ephemeral; supply them at plan and apply,
and increment `credentials_version` when rotating them.

Telemetry is enabled by default. Supply `location` when enabled, or set
`enable_telemetry = false` to omit the subscription-scoped empty ARM deployment
and its telemetry-only location requirement. Telemetry needs deployment
read/write/delete permissions at the active subscription scope.

## Switching and adoption

A direct caller can switch between this source and `project-connection` while
keeping the **same module call address**, keys/count and provider binding.
Both sources own `azapi_resource.this`, with the same scalar `resource_id` and
`name` outputs and `model_references` map. No moved block is needed for that
source-only switch. Reinitialize and inspect the saved plan before applying.
With telemetry enabled, switching sources changes the module-specific telemetry
prefix and can replace the empty telemetry deployment; this is separate from the
connection's identity.
Disabling name preservation by switching back to the ordinary source can
replace a connection if configured `name` differs from the retained state name;
first restore `name` to the `name` output to avoid that replacement.

When a composing module replaces its own resource with this child, the composing
module must include an exact static move, for example:

```hcl
moved {
  from = azapi_resource.connection_search[0]
  to   = module.search_connection[0].azapi_resource.this
}
```

That block belongs to the module that owns the old address, not this child.
Match the actual call address and indices; there is no wildcard move across
arbitrary collection boundaries. Never configure two owners for the same object.
Moves preserve state binding, while this child's static lifecycle preserves
ignored-name semantics. Import requires the existing ARM ID and a separately
reviewed ownership handoff. No generic adoption/import toggle is provided.

These are local Terraform contracts, not evidence of an applied Azure upgrade.
Verify the released-baseline upgrade, refreshed convergence and cleanup in an
authorized isolated Azure scope before claiming deployment or migration readiness.
Reverting source does not undo Azure or state mutations.
