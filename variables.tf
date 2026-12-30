variable "kind" {
  type        = string
  description = "(Optional) Specifies the type of Cognitive Service Account that should be created. Possible values are `Academic`, `AIServices`, `AnomalyDetector`, `Bing.Autosuggest`, `Bing.Autosuggest.v7`, `Bing.CustomSearch`, `Bing.Search`, `Bing.Search.v7`, `Bing.Speech`, `Bing.SpellCheck`, `Bing.SpellCheck.v7`, `CognitiveServices`, `ComputerVision`, `ContentModerator`, `ContentSafety`, `ConversationalLanguageUnderstanding`, `CustomSpeech`, `CustomVision.Prediction`, `CustomVision.Training`, `Emotion`, `Face`, `FormRecognizer`, `HealthInsights`, `ImmersiveReader`, `Internal.AllInOne`, `LanguageAuthoring`, `LUIS`, `LUIS.Authoring`, `MetricsAdvisor`, `OpenAI`, `Personalizer`, `QnAMaker`, `QnAMaker.v2`, `Recommendations`, `SpeakerRecognition`, `Speech`, `SpeechServices`, `SpeechTranslation`, `TextAnalytics`, `TextTranslation` and `WebLM`. Changing this forces a new resource to be created."
  nullable    = false
}

variable "location" {
  type        = string
  description = "(Required) Specifies the supported Azure location where the resource exists. Changing this forces a new resource to be created."
  nullable    = false
}

variable "name" {
  type        = string
  description = "(Required) Specifies the name of the Cognitive Service or AI Service Account. Changing this forces a new resource to be created."
  nullable    = false
}

variable "parent_id" {
  type        = string
  description = "(Required) The parent resource ID where the Cognitive Service or AI Service Account is created. This should be the ID of the resource group. Changing this forces a new resource to be created."
  nullable    = false

  validation {
    condition     = can(provider::azapi::parse_resource_id("Microsoft.Resources/resourceGroups", var.parent_id))
    error_message = "The parent_id must be a valid Azure Resource Group ID in the format: /subscriptions/{subscriptionId}/resourceGroups/{resourceGroupName}"
  }
}

variable "sku_name" {
  type        = string
  description = "(Required) Specifies the SKU Name for this Cognitive Service or AI Service Account. Possible values are `F0`, `F1`, `S0`, `S`, `S1`, `S2`, `S3`, `S4`, `S5`, `S6`, `P0`, `P1`, `P2`, `E0` and `DC0`."
  nullable    = false
}

variable "agent_hosting_configurations" {
  type = list(object({
    name                                    = string
    hosting_type                            = optional(string, "ManagedCluster")
    cluster_resource_id                     = string
    hosting_management_identity_resource_id = string
    storage_account_resource_id             = string
    workload_identity_resource_id           = string
  }))
  default     = []
  description = <<DESCRIPTION
THIS IS A VARIABLE USED FOR A PREVIEW SERVICE/FEATURE, MICROSOFT MAY NOT PROVIDE SUPPORT FOR THIS, PLEASE CHECK THE PRODUCT DOCS FOR CLARIFICATION.

Agent hosting configurations that run Foundry hosted agents on your own AKS cluster. Defaults to none. Requires `kind = "AIServices"` and an API version in `resource_types.cognitiveservices_accounts` that supports `agentHostingConfigurations`, for example `Microsoft.CognitiveServices/accounts@2026-07-15-preview`. The roles of the hosting identity must exist before the account is created; see the [product documentation](https://learn.microsoft.com/azure/foundry/concepts/administrator-guide).

- `name` - (Required) Name of the hosting configuration, for example `default`.
- `hosting_type` - (Optional) Hosting type. Defaults to `ManagedCluster`.
- `cluster_resource_id` - (Required) Resource ID of the AKS cluster that runs the agents.
- `hosting_management_identity_resource_id` - (Required) Resource ID of the user-assigned identity Foundry uses to manage the cluster.
- `storage_account_resource_id` - (Required) Resource ID of the storage account for session snapshots.
- `workload_identity_resource_id` - (Required) Resource ID of the user-assigned identity used by the agent workloads.
DESCRIPTION
  nullable    = false

  validation {
    condition     = length(var.agent_hosting_configurations) == 0 || var.kind == "AIServices"
    error_message = "Agent hosting configurations require an AIServices account."
  }
  validation {
    condition     = length(distinct([for c in var.agent_hosting_configurations : c.name])) == length(var.agent_hosting_configurations)
    error_message = "Each agent hosting configuration must have a unique `name`."
  }
  validation {
    condition     = alltrue([for c in var.agent_hosting_configurations : can(provider::azapi::parse_resource_id("Microsoft.ContainerService/managedClusters", c.cluster_resource_id))])
    error_message = "`cluster_resource_id` must be a valid Microsoft.ContainerService/managedClusters resource ID."
  }
  validation {
    condition = alltrue(flatten([for c in var.agent_hosting_configurations : [
      can(provider::azapi::parse_resource_id("Microsoft.ManagedIdentity/userAssignedIdentities", c.hosting_management_identity_resource_id)),
      can(provider::azapi::parse_resource_id("Microsoft.ManagedIdentity/userAssignedIdentities", c.workload_identity_resource_id)),
    ]]))
    error_message = "`hosting_management_identity_resource_id` and `workload_identity_resource_id` must be valid Microsoft.ManagedIdentity/userAssignedIdentities resource IDs."
  }
  validation {
    condition     = alltrue([for c in var.agent_hosting_configurations : can(provider::azapi::parse_resource_id("Microsoft.Storage/storageAccounts", c.storage_account_resource_id))])
    error_message = "`storage_account_resource_id` must be a valid Microsoft.Storage/storageAccounts resource ID."
  }
  validation {
    condition     = length(var.agent_hosting_configurations) == 0 || endswith(var.resource_types.cognitiveservices_accounts, "-preview")
    error_message = "Agent hosting configurations need a preview API version in `resource_types.cognitiveservices_accounts`, for example `Microsoft.CognitiveServices/accounts@2026-07-15-preview`."
  }
}

variable "allow_project_management" {
  type        = bool
  default     = false
  description = "Specifies whether this resource support project management as child resources, used as containers for access management, data isolation and cost in AI Foundry."
  nullable    = false
}

variable "aml_workspace" {
  type = object({
    resource_id        = string
    identity_client_id = optional(string, null)
  })
  default     = null
  description = <<DESCRIPTION
  Controls the AML Workspace configuration on this resource. The following properties can be specified:

 - `resource_id` - (Required) Full resource id of a Microsoft.AMLWorkspace resource.
 - `identity_client_id` - (Optional) The client ID of the managed identity associated with the AML Workspace resource.
  DESCRIPTION

  validation {
    condition     = var.aml_workspace == null || can(provider::azapi::parse_resource_id("Microsoft.MachineLearningServices/workspaces", var.aml_workspace.resource_id))
    error_message = "`aml_workspace.resource_id` must be a valid Microsoft.MachineLearningServices/workspaces resource ID."
  }
}

variable "associated_projects" {
  type        = list(string)
  default     = []
  description = "(Optional) Specifies the projects, by project name, that are associated with this resource."
}

variable "cognitive_deployments" {
  type = map(object({
    name                       = string
    rai_policy_name            = optional(string)
    spillover_deployment_name  = optional(string)
    version_upgrade_option     = optional(string, "OnceNewDefaultVersionAvailable")
    dynamic_throttling_enabled = optional(bool, false)
    tags                       = optional(map(string), null)
    model = object({
      format  = string
      name    = string
      version = optional(string)
    })
    model_provider_data = optional(object({
      organization_name = string
      country_code      = string
      industry          = string
    }), null)
    scale = object({
      capacity = optional(number, 1)
      family   = optional(string)
      size     = optional(string)
      tier     = optional(string)
      type     = string
    })
    retry = optional(object({
      error_message_regex  = list(string)
      interval_seconds     = optional(number, 30)
      max_interval_seconds = optional(number, 300)
    }))
    timeouts = optional(object({
      create = optional(string)
      delete = optional(string)
      read   = optional(string)
      update = optional(string)
    }))
  }))
  default     = {}
  description = <<-DESCRIPTION
 - `name` - (Required) The name of the Cognitive Services Account Deployment. Changing this forces a new resource to be created.
 - `rai_policy_name` - (Optional) The name of RAI policy.
 - `spillover_deployment_name` - (Optional) Name of an existing compatible deployment to receive overflow when the source deployment reaches its throughput limit. Provision the target first.
 - `version_upgrade_option` - (Optional) Deployment model version upgrade option. Possible values are `OnceNewDefaultVersionAvailable`, `OnceCurrentVersionExpired`, and `NoAutoUpgrade`. Defaults to `OnceNewDefaultVersionAvailable`. Changing this forces a new resource to be created.
 - `dynamic_throttling_enabled` - (Optional) Whether dynamic throttling is enabled. Defaults to `false`.
 - `tags` - (Optional) Tags for this deployment. Omitted or null tags retain provider defaults; account tags are not inherited. An empty map explicitly selects no tags.

 ---
 `model` block supports the following:
 - `format` - (Required) The format of the Cognitive Services Account Deployment model. Changing this forces a new resource to be created. Common values are `OpenAI` and `Anthropic`.
 - `name` - (Required) The name of the Cognitive Services Account Deployment model. Changing this forces a new resource to be created.
 - `version` - (Optional) The version of Cognitive Services Account Deployment model. If `version` is not specified, the default version of the model at the time will be assigned.

 ---
 `model_provider_data` block supports the following:
 - `organization_name` - (Required) The name of the organization accepting the partner model's terms.
 - `country_code` - (Required) Two-letter country or region code of the organization.
 - `industry` - (Required) Industry accepted by the provider. Use a lowercase value for Anthropic.

 For Anthropic Claude, submitting this block can accept [Marketplace terms](https://learn.microsoft.com/azure/developer/ai/how-to/deploy-claude-foundry#terms-of-use) and incur charges. Supply accurate information only when authorized. These values are stored in Terraform state. Omit the block for first-party OpenAI models.

 ---
 `scale` block supports the following:
 - `capacity` - (Optional) Tokens-per-Minute (TPM). The unit of measure for this field is in the thousands of Tokens-per-Minute. Defaults to `1` which means that the limitation is `1000` tokens per minute. If the resources SKU supports scale in/out then the capacity field should be included in the resources' configuration. If the scale in/out is not supported by the resources SKU then this field can be safely omitted. For more information about TPM please see the [product documentation](https://learn.microsoft.com/azure/ai-services/openai/how-to/quota?tabs=rest). Defaults to `1`.
 - `family` - (Optional) If the service has different generations of hardware, for the same SKU, then that can be captured here. Changing this forces a new resource to be created.
 - `size` - (Optional) The SKU size. When the name field is the combination of tier and some other value, this would be the standalone code. Changing this forces a new resource to be created.
 - `tier` - (Optional) Possible values are `Free`, `Basic`, `Standard`, `Premium`, `Enterprise`. Changing this forces a new resource to be created.
 - `type` - (Required) The name of the SKU. Ex

 ---
 `retry` block supports the following:
 - `error_message_regex` - (Required) A list of regular expressions to match against error messages. If any of the regular expressions match, the request will be retried.
 - `interval_seconds` - (Optional) The base number of seconds to wait between retries. Defaults to `30`.
 - `max_interval_seconds` - (Optional) The maximum number of seconds to wait between retries. Defaults to `300`.

 ---
 `timeouts` block supports the following:
 - `create` - (Defaults to 30 minutes) Used when creating the Cognitive Services Account Deployment.
 - `delete` - (Defaults to 30 minutes) Used when deleting the Cognitive Services Account Deployment.
 - `read` - (Defaults to 5 minutes) Used when retrieving the Cognitive Services Account Deployment.
 - `update` - (Defaults to 30 minutes) Used when updating the Cognitive Services Account Deployment.
DESCRIPTION
  nullable    = false
}

variable "custom_question_answering_search_service_id" {
  type        = string
  default     = null
  description = "(Optional) If `kind` is `TextAnalytics` this specifies the ID of the Search service."

  validation {
    condition     = var.custom_question_answering_search_service_id == null || can(provider::azapi::parse_resource_id("Microsoft.Search/searchServices", var.custom_question_answering_search_service_id))
    error_message = "`custom_question_answering_search_service_id` must be a valid Microsoft.Search/searchServices resource ID."
  }
}

variable "custom_question_answering_search_service_key" {
  type        = string
  default     = null
  description = "(Optional) If `kind` is `TextAnalytics` this specifies the key of the Search service."
  sensitive   = true
}

variable "custom_subdomain_name" {
  type        = string
  default     = null
  description = "(Optional) The subdomain name used for token-based authentication. This property is required when `network_acls` is specified. Changing this forces a new resource to be created."
}

variable "customer_managed_key" {
  type = object({
    key_vault_key_uri = string
    user_assigned_identity = optional(object({
      client_id = string
    }), null)
  })
  default     = null
  description = <<DESCRIPTION
Encryption key for the account. Omit to use service-managed encryption on new accounts.

- `key_vault_key_uri` - HTTPS Key Vault or Managed HSM key URI. Azure OpenAI requires a version. Supply the new versioned URI after rotation. Omit the version only for services that support versionless keys.
- `user_assigned_identity` - Optional identity authorized to get, wrap and unwrap the key. Otherwise the account's system identity must already have access.
- `user_assigned_identity.client_id` - Client ID of that identity. Also assign its resource ID through `managed_identities.user_assigned_resource_ids`.
DESCRIPTION

  validation {
    condition     = var.customer_managed_key == null || can(regex("^https://[^/]+/keys/[^/]+(/[^/]+)?$", var.customer_managed_key.key_vault_key_uri))
    error_message = "`customer_managed_key.key_vault_key_uri` must be a Key Vault or Managed HSM key URI, in the form `https://{vaultHost}/keys/{keyName}` or `https://{vaultHost}/keys/{keyName}/{keyVersion}`."
  }
  validation {
    condition     = var.customer_managed_key == null || var.customer_managed_key.user_assigned_identity == null || can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.customer_managed_key.user_assigned_identity.client_id))
    error_message = "`customer_managed_key.user_assigned_identity.client_id` must be a valid GUID."
  }
}

variable "default_project" {
  type        = string
  default     = null
  description = "(Optional) Specifies the project, by project name, that is targeted when data plane endpoints are called without a project parameter."
}

variable "deployment_serialization_enabled" {
  type        = bool
  default     = true
  description = "(Optional) Whether to enable serialized creation of cognitive deployments to avoid operation conflicts. When enabled, all deployments will be created sequentially by locking on the parent cognitive account resource. This prevents the '409 Conflict' errors that can occur when creating multiple deployments simultaneously. Users may choose to disable this if they prefer to handle deployment conflicts through other means or if they are only creating single deployments. Defaults to `false`."
  nullable    = false
}

variable "diagnostic_settings" {
  type = map(object({
    name = optional(string, null)
    logs = optional(set(object({
      category       = optional(string, null)
      category_group = optional(string, null)
      enabled        = optional(bool, true)
      retention_policy = optional(object({
        days    = optional(number, 0)
        enabled = optional(bool, false)
      }), {})
    })), [])
    metrics = optional(set(object({
      category = optional(string, null)
      enabled  = optional(bool, true)
      retention_policy = optional(object({
        days    = optional(number, 0)
        enabled = optional(bool, false)
      }), {})
    })), [])
    log_analytics_destination_type           = optional(string, "Dedicated")
    workspace_resource_id                    = optional(string, null)
    storage_account_resource_id              = optional(string, null)
    event_hub_authorization_rule_resource_id = optional(string, null)
    event_hub_name                           = optional(string, null)
    marketplace_partner_resource_id          = optional(string, null)
  }))
  default     = {}
  description = <<DESCRIPTION
A map of diagnostic settings to create on the resource. The map key is deliberately arbitrary to avoid issues where map keys maybe unknown at plan time.

- `name` - (Optional) The name of the diagnostic setting. One will be generated if not set, however this will not be unique if you want to create multiple diagnostic setting resources.
- `logs` - (Optional) A set of log entries to send to the destination. Each entry has the following attributes:
  - `category` - (Optional) The name of a specific log category to enable. Mutually exclusive with `category_group`.
  - `category_group` - (Optional) The name of a log category group to enable (for example, `allLogs` or `audit`). Mutually exclusive with `category`.
  - `enabled` - (Optional) Whether the log entry is enabled. Defaults to `true`.
  - `retention_policy` - (Optional) The retention policy for the log entry.
    - `days` - (Optional) The retention period in days. Defaults to `0` (retain indefinitely).
    - `enabled` - (Optional) Whether the retention policy is enabled. Defaults to `false`.
- `metrics` - (Optional) A set of metric entries to send to the destination. Each entry has the following attributes:
  - `category` - (Optional) The name of the metric category to enable.
  - `enabled` - (Optional) Whether the metric entry is enabled. Defaults to `true`.
  - `retention_policy` - (Optional) The retention policy for the metric entry, with the same `days` and `enabled` attributes as `logs.retention_policy`.
- `log_analytics_destination_type` - (Optional) The destination type for the diagnostic setting. Possible values are `Dedicated` and `AzureDiagnostics`. Defaults to `Dedicated`.
- `workspace_resource_id` - (Optional) The resource ID of the log analytics workspace to send logs and metrics to.
- `storage_account_resource_id` - (Optional) The resource ID of the storage account to send logs and metrics to.
- `event_hub_authorization_rule_resource_id` - (Optional) The resource ID of the event hub authorization rule to send logs and metrics to.
- `event_hub_name` - (Optional) The name of the event hub. If none is specified, the default event hub will be selected.
- `marketplace_partner_resource_id` - (Optional) The full ARM resource ID of the Marketplace resource to which you would like to send Diagnostic Logs.
DESCRIPTION
  nullable    = false

  validation {
    condition     = alltrue([for _, v in var.diagnostic_settings : contains(["Dedicated", "AzureDiagnostics"], v.log_analytics_destination_type)])
    error_message = "Log analytics destination type must be one of: 'Dedicated', 'AzureDiagnostics'."
  }
  validation {
    condition = alltrue([
      for _, v in var.diagnostic_settings : alltrue([
        for l in v.logs : (l.category != null) != (l.category_group != null)
      ])
    ])
    error_message = "Each log entry must set exactly one of `category` or `category_group`."
  }
  validation {
    condition = alltrue(
      [
        for _, v in var.diagnostic_settings :
        v.workspace_resource_id != null || v.storage_account_resource_id != null || v.event_hub_authorization_rule_resource_id != null || v.marketplace_partner_resource_id != null
      ]
    )
    error_message = "At least one of `workspace_resource_id`, `storage_account_resource_id`, `marketplace_partner_resource_id`, or `event_hub_authorization_rule_resource_id`, must be set."
  }
  validation {
    condition = alltrue([
      for _, v in var.diagnostic_settings :
      v.workspace_resource_id == null || can(provider::azapi::parse_resource_id("Microsoft.OperationalInsights/workspaces", v.workspace_resource_id))
    ])
    error_message = "Each `workspace_resource_id` must be a valid Log Analytics workspace resource ID, or null."
  }
  validation {
    condition = alltrue([
      for _, v in var.diagnostic_settings :
      v.storage_account_resource_id == null || can(provider::azapi::parse_resource_id("Microsoft.Storage/storageAccounts", v.storage_account_resource_id))
    ])
    error_message = "Each `storage_account_resource_id` must be a valid storage account resource ID, or null."
  }
  validation {
    condition = alltrue([
      for _, v in var.diagnostic_settings :
      v.event_hub_authorization_rule_resource_id == null || can(provider::azapi::parse_resource_id("Microsoft.EventHub/namespaces/authorizationRules", v.event_hub_authorization_rule_resource_id))
    ])
    error_message = "Each `event_hub_authorization_rule_resource_id` must be a valid Event Hub namespace authorization rule resource ID, or null."
  }
}

variable "dynamic_throttling_enabled" {
  type        = bool
  default     = false
  description = "(Optional) Whether to enable the dynamic throttling for this Cognitive Service Account."
  nullable    = false
}

variable "enable_telemetry" {
  type        = bool
  default     = true
  description = <<DESCRIPTION
This variable controls whether or not telemetry is enabled for the module.
For more information see <https://aka.ms/avm/telemetryinfo>.
If it is set to false, then no telemetry will be collected.
DESCRIPTION
  nullable    = false
}

variable "fqdns" {
  type        = list(string)
  default     = []
  description = "(Optional) List of FQDNs allowed for the Cognitive Account."
}

variable "is_hsm_key" {
  type        = bool
  default     = false
  description = "Set to true for Managed HSM to retain the legacy managed_hsm_key_id output shape. The key URI controls encryption for both vault types."
  nullable    = false
}

variable "local_auth_enabled" {
  type        = bool
  default     = null
  description = "(Optional) Whether local authentication methods is enabled for the Cognitive Account. Defaults to `true`."
}

variable "lock" {
  type = object({
    kind  = string
    name  = optional(string, null)
    notes = optional(string, null)
  })
  default     = null
  description = <<DESCRIPTION
Controls the Resource Lock configuration for this resource. The following properties can be specified:

- `kind` - (Required) The type of lock. Possible values are `\"CanNotDelete\"` and `\"ReadOnly\"`.
- `name` - (Optional) The name of the lock. If not specified, a name will be generated based on the `kind` value. Changing this forces the creation of a new resource.
- `notes` - (Optional) Notes about the lock. This value maps to `Microsoft.Authorization/locks.properties.notes`.
DESCRIPTION

  validation {
    condition     = var.lock != null ? contains(["CanNotDelete", "ReadOnly"], var.lock.kind) : true
    error_message = "Lock kind must be either `\"CanNotDelete\"` or `\"ReadOnly\"`."
  }
}

variable "managed_identities" {
  type = object({
    system_assigned            = optional(bool, false)
    user_assigned_resource_ids = optional(set(string), [])
  })
  default     = {}
  description = <<DESCRIPTION
Controls the Managed Identity configuration on this resource. The following properties can be specified:

- `system_assigned` - (Optional) Specifies if the System Assigned Managed Identity should be enabled.
- `user_assigned_resource_ids` - (Optional) Specifies a list of User Assigned Managed Identity resource IDs to be assigned to this resource.
DESCRIPTION
  nullable    = false

  validation {
    condition = alltrue([
      for id in var.managed_identities.user_assigned_resource_ids :
      can(provider::azapi::parse_resource_id("Microsoft.ManagedIdentity/userAssignedIdentities", id))
    ])
    error_message = "Each entry in `managed_identities.user_assigned_resource_ids` must be a valid user-assigned managed identity resource ID."
  }
}

variable "metrics_advisor_aad_client_id" {
  type        = string
  default     = null
  description = "(Optional) The Azure AD Client ID (Application ID). This attribute is only set when kind is `MetricsAdvisor`. Changing this forces a new resource to be created."
}

variable "metrics_advisor_aad_tenant_id" {
  type        = string
  default     = null
  description = "(Optional) The Azure AD Tenant ID. This attribute is only set when kind is `MetricsAdvisor`. Changing this forces a new resource to be created."
}

variable "metrics_advisor_super_user_name" {
  type        = string
  default     = null
  description = "(Optional) The super user of Metrics Advisor. This attribute is only set when kind is `MetricsAdvisor`. Changing this forces a new resource to be created."
}

variable "metrics_advisor_website_name" {
  type        = string
  default     = null
  description = "(Optional) The website name of Metrics Advisor. This attribute is only set when kind is `MetricsAdvisor`. Changing this forces a new resource to be created."
}

variable "network_acls" {
  type = object({
    default_action = string
    ip_rules       = optional(set(string))
    virtual_network_rules = optional(set(object({
      ignore_missing_vnet_service_endpoint = optional(bool)
      subnet_id                            = string
    })))
    bypass = optional(string)
  })
  default     = null
  description = <<-DESCRIPTION
 - `default_action` - (Required) The Default Action to use when no rules match from `ip_rules` / `virtual_network_rules`. Possible values are `Allow` and `Deny`.
 - `ip_rules` - (Optional) One or more IP Addresses, or CIDR Blocks which should be able to access the Cognitive Account.
 - `bypass` - (Optional) Whether to allow trusted Azure Services to access the service. Possible values are `None` and `AzureServices`

 ---
 `virtual_network_rules` block supports the following:
 - `ignore_missing_vnet_service_endpoint` - (Optional) Whether ignore missing vnet service endpoint or not. Default to `false`.
 - `subnet_id` - (Required) The ID of the subnet which should be able to access this Cognitive Account.
DESCRIPTION

  validation {
    condition = var.network_acls == null ? true : var.network_acls.virtual_network_rules == null ? true : alltrue([
      for rule in var.network_acls.virtual_network_rules : can(provider::azapi::parse_resource_id("Microsoft.Network/virtualNetworks/subnets", rule.subnet_id))
    ])
    error_message = "Each network ACL subnet_id must be a valid subnet resource ID."
  }
}

variable "network_injections" {
  type = object({
    subnet_id                         = string
    scenario                          = string
    microsoft_managed_network_enabled = optional(bool, false)
  })
  default     = null
  description = <<DESCRIPTION
  Controls the Network Injections on this resource. The following properties can be specified:
 - `subnet_id` - (Required) Full resource id of the Subnet resource.
 - `scenario` - (Required) The scenario for the network injection. Only `agent` is supported.
 - `microsoft_managed_network_enabled` - (Optional) Whether to use a Microsoft managed network.
  DESCRIPTION

  validation {
    condition = (
      var.network_injections == null ||
      try(var.network_injections.scenario == null || var.network_injections.scenario == "agent", true)
    )
    error_message = "If specified, the value of 'scenario' must be \"agent\"."
  }
  validation {
    condition     = var.network_injections == null || can(provider::azapi::parse_resource_id("Microsoft.Network/virtualNetworks/subnets", var.network_injections.subnet_id))
    error_message = "`network_injections.subnet_id` must be a valid Microsoft.Network/virtualNetworks/subnets resource ID."
  }
}

variable "outbound_network_access_restricted" {
  type        = bool
  default     = null
  description = "(Optional) Whether outbound network access is restricted for the Cognitive Account. Defaults to `false`."
}

variable "private_endpoints" {
  type = map(object({
    name = optional(string, null)
    role_assignments = optional(map(object({
      name                                   = optional(string, null)
      role_definition_id_or_name             = string
      principal_id                           = string
      description                            = optional(string, null)
      skip_service_principal_aad_check       = optional(bool, false)
      condition                              = optional(string, null)
      condition_version                      = optional(string, null)
      delegated_managed_identity_resource_id = optional(string, null)
      principal_type                         = optional(string, null)
    })), {})
    lock = optional(object({
      kind  = string
      name  = optional(string, null)
      notes = optional(string, null)
    }), null)
    tags                                    = optional(map(string), null)
    subnet_resource_id                      = string
    subresource_name                        = optional(string, null)
    private_dns_zone_group_name             = optional(string, "default")
    private_dns_zone_resource_ids           = optional(set(string), [])
    application_security_group_associations = optional(map(string), {})
    private_service_connection_name         = optional(string, null)
    network_interface_name                  = optional(string, null)
    location                                = optional(string, null)
    resource_group_name                     = optional(string, null)
    ip_configurations = optional(map(object({
      name               = string
      private_ip_address = string
      member_name        = optional(string)
    })), {})
  }))
  default     = {}
  description = <<DESCRIPTION
A map of private endpoints to create on the Cognitive Service Account. The map key is deliberately arbitrary to avoid issues where map keys maybe unknown at plan time.

- `name` - (Optional) The name of the private endpoint. One will be generated if not set.
- `role_assignments` - (Optional) A map of role assignments to create on the private endpoint. The map key is deliberately arbitrary to avoid issues where map keys maybe unknown at plan time. See `var.role_assignments` for more information.
  - `name` - (Optional) The name of the role assignment. If not set, a random UUID will be generated. Changing this forces the creation of a new resource.
  - `role_definition_id_or_name` - The ID or name of the role definition to assign to the principal.
  - `principal_id` - The ID of the principal to assign the role to.
  - `description` - (Optional) The description of the role assignment.
  - `skip_service_principal_aad_check` - (Optional) AzureRM compatibility flag. AzAPI does not perform this Azure Active Directory check, so this flag has no effect and does not set `principal_type`.
  - `condition` - (Optional) The condition which will be used to scope the role assignment.
  - `condition_version` - (Optional) The version of the condition syntax. Leave as `null` if you are not using a condition, if you are then valid values are '2.0'.
  - `delegated_managed_identity_resource_id` - (Optional) The delegated Azure Resource Id which contains a Managed Identity. This field is only used in cross-tenant scenario.
  - `principal_type` - (Optional) The type of the `principal_id`. Possible values are `User`, `Group` and `ServicePrincipal`. It is necessary to explicitly set this attribute when creating role assignments if the principal creating the assignment is constrained by ABAC rules that filters on the PrincipalType attribute.
- `lock` - (Optional) The lock to apply to the private endpoint. If not set, no lock is created.
  - `kind` - (Required) The type of lock. Possible values are `\"CanNotDelete\"` and `\"ReadOnly\"`.
  - `name` - (Optional) The name of the lock. If not specified, the provider generates a name. Changing this forces the creation of a new resource.
  - `notes` - (Optional) Notes about the lock. This value maps to `Microsoft.Authorization/locks.properties.notes`.
- `tags` - (Optional) A mapping of tags to assign to the private endpoint. Parent resource tags are not inherited.
- `subnet_resource_id` - The resource ID of the subnet to deploy the private endpoint in.
- `subresource_name` - (Optional) The name of the sub resource for the private endpoint. Defaults to `account` when omitted or null.
- `private_dns_zone_group_name` - (Optional) The name of the private DNS zone group. Defaults to `default`.
- `private_dns_zone_resource_ids` - (Optional) A set of resource IDs of private DNS zones to associate with the private endpoint. Defaults to an empty set. When this module manages DNS zone groups, the group is created even when this set is empty.
- `application_security_group_associations` - (Optional) A map of resource IDs of application security groups to associate with the private endpoint. The map key is deliberately arbitrary to avoid issues where map keys maybe unknown at plan time.
- `private_service_connection_name` - (Optional) The name of the private service connection. One will be generated if not set.
- `network_interface_name` - (Optional) The name of the network interface. An existing endpoint's custom network interface name is preserved when not set; otherwise one will be generated.
- `location` - (Optional) The Azure location where the resources will be deployed. Defaults to `var.location`.
- `resource_group_name` - (Optional) The resource group resource ID where the private endpoint resources will be deployed. A resource group name in the parent resource's subscription is also accepted. Defaults to the resource group of the parent resource.
- `ip_configurations` - (Optional) A map of IP configurations to create on the private endpoint. If not specified the platform will create one. The map key is deliberately arbitrary to avoid issues where map keys maybe unknown at plan time.
  - `name` - The name of the IP configuration.
  - `private_ip_address` - The private IP address of the IP configuration.
  - `member_name` - (Optional) The private IP configuration member name. Defaults to `default` when omitted or null.
DESCRIPTION
  nullable    = false

  validation {
    condition = alltrue([
      for _, v in var.private_endpoints :
      can(provider::azapi::parse_resource_id("Microsoft.Network/virtualNetworks/subnets", v.subnet_resource_id))
    ])
    error_message = "Each `private_endpoints[*].subnet_resource_id` must be a valid subnet resource ID."
  }
  validation {
    condition = alltrue(flatten([
      for _, v in var.private_endpoints : [
        for id in v.private_dns_zone_resource_ids :
        can(provider::azapi::parse_resource_id("Microsoft.Network/privateDnsZones", id))
      ]
    ]))
    error_message = "Each entry in `private_endpoints[*].private_dns_zone_resource_ids` must be a valid private DNS zone resource ID."
  }
  validation {
    condition = alltrue(flatten([
      for _, v in var.private_endpoints : [
        for _, asg in v.application_security_group_associations :
        can(provider::azapi::parse_resource_id("Microsoft.Network/applicationSecurityGroups", asg))
      ]
    ]))
    error_message = "Each value in `private_endpoints[*].application_security_group_associations` must be a valid application security group resource ID."
  }
  validation {
    condition = alltrue(flatten([
      for _, v in var.private_endpoints : [
        for _, ra in v.role_assignments :
        ra.delegated_managed_identity_resource_id == null || can(provider::azapi::parse_resource_id("Microsoft.ManagedIdentity/userAssignedIdentities", ra.delegated_managed_identity_resource_id))
      ]
    ]))
    error_message = "Each `private_endpoints[*].role_assignments[*].delegated_managed_identity_resource_id` must be a valid user-assigned managed identity resource ID, or null."
  }
}

variable "private_endpoints_manage_dns_zone_group" {
  type        = bool
  default     = true
  description = "Whether to manage private DNS zone groups with this module. If set to false, you must manage private DNS zone groups externally, e.g. using Azure Policy."
  nullable    = false
}

variable "public_network_access_enabled" {
  type        = bool
  default     = true
  description = "(Optional) Whether public network access is allowed for the Cognitive Account. Defaults to `true`."
  nullable    = false
}

variable "qna_runtime_endpoint" {
  type        = string
  default     = null
  description = "(Optional) A URL to link a QnAMaker cognitive account to a QnA runtime."
}

variable "rai_monitor_config" {
  type = object({
    adx_storage_resource_id = string
    identity_client_id      = optional(string, null)
  })
  default     = null
  description = <<DESCRIPTION
  Controls the Rai Monitor configuration on this resource. The following properties can be specified:
 - `adx_storage_resource_id` - (Required) Full resource id of Storage.
 - `identity_client_id` - (Optional) The client ID of the managed identity associated with the Storage.
  DESCRIPTION

  validation {
    condition     = var.rai_monitor_config == null || can(provider::azapi::parse_resource_id("Microsoft.Storage/storageAccounts", var.rai_monitor_config.adx_storage_resource_id))
    error_message = "`rai_monitor_config.adx_storage_resource_id` must be a valid Microsoft.Storage/storageAccounts resource ID."
  }
}

variable "rai_policies" {
  type = map(object({
    name             = string
    base_policy_name = string
    mode             = string
    tags             = optional(map(string), null)
    content_filters = optional(list(object({
      blocking           = bool
      enabled            = bool
      name               = string
      severity_threshold = string
      source             = string
    })))
    custom_block_lists = optional(list(object({
      source          = string
      block_list_name = string
      blocking        = bool
    })))
    retry = optional(object({
      error_message_regex  = optional(list(string))
      interval_seconds     = optional(number)
      max_interval_seconds = optional(number)
    }))
    timeouts = optional(object({
      create = optional(string)
      delete = optional(string)
      read   = optional(string)
      update = optional(string)
    }))
  }))
  default     = {}
  description = <<-DESCRIPTION
 - `name` - (Required) The name of the RAI policy. Changing this forces a new resource to be created.
 - `base_policy_name` - (Required) The name of the base policy. Changing this forces a new resource to be created.
 - `mode` - Rai policy mode. The enum value mapping is as below: `Default`, `Deferred`, `Blocking`, `Asynchronous_filter`. Please use 'Asynchronous_filter' after 2024-10-01. It is the same as 'Deferred' in previous version.
 - `tags` - (Optional) Tags for this policy. Omitted or null tags retain provider defaults; account tags are not inherited. An empty map explicitly selects no tags.

 ---
 `content_filters` block supports the following:
 - `name` - (Required) Name of ContentFilter.
 - `enabled` - (Required) If the ContentFilter is enabled.
 - `severity_threshold` - (Required) Level at which content is filtered. Possible values are `Low`, `Medium`, `High`.
 - `blocking` - (Required) If blocking would occur.
 - `source` - (Required) Content source to apply the Content Filters. Possible values are `Prompt`, `Completion`.

 ---
 `custom_block_lists` block supports the following:
 - `source` - (Required) Content source to apply the Custom Block Lists. Possible values are `Prompt`, `Completion`.
 - `block_list_name` - (Required) Name of ContentFilter.
 - `blocking` - (Required) If blocking would occur.

 ---
 `retry` block supports the following (per AVM TFFR7; overrides the module-level `var.retry` for this policy):
 - `error_message_regex`  - (Optional) A list of regex patterns matching error messages that trigger a retry.
 - `interval_seconds`     - (Optional) Initial interval between retries in seconds.
 - `max_interval_seconds` - (Optional) Maximum interval between retries in seconds.

 ---
 `timeouts` block supports the following (overrides the module-level `var.timeouts` for this policy):
 - `create` - (Optional) Used when creating the RAI policy.
 - `delete` - (Optional) Used when deleting the RAI policy.
 - `read`   - (Optional) Used when retrieving the RAI policy.
 - `update` - (Optional) Used when updating the RAI policy.
DESCRIPTION
  nullable    = false
}

variable "retry" {
  type = object({
    error_message_regex  = optional(list(string))
    interval_seconds     = optional(number)
    max_interval_seconds = optional(number)
  })
  default     = null
  description = <<DESCRIPTION
Retry settings for the account, extensions and child modules. With `null`, each resource retains its default retry behavior.

Per-item overrides may be supplied through `cognitive_deployments[*].retry` and
`rai_policies[*].retry`; when set, the per-item value wins.

- `error_message_regex`  - (Optional) A list of regex patterns matching error messages that trigger a retry.
- `interval_seconds`     - (Optional) Initial interval between retries in seconds.
- `max_interval_seconds` - (Optional) Maximum interval between retries in seconds.

See <https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource#retry> for full semantics.
DESCRIPTION
}

variable "role_assignments" {
  type = map(object({
    name                                   = optional(string, null)
    role_definition_id_or_name             = string
    principal_id                           = string
    description                            = optional(string, null)
    skip_service_principal_aad_check       = optional(bool, false)
    condition                              = optional(string, null)
    condition_version                      = optional(string, null)
    delegated_managed_identity_resource_id = optional(string, null)
    principal_type                         = optional(string, null)
  }))
  default     = {}
  description = <<DESCRIPTION
A map of role assignments to create on the Cognitive Services account. The map key is deliberately arbitrary to avoid issues where map keys maybe unknown at plan time.

- `name` - (Optional) The name of the role assignment. If not set, a random UUID will be generated. Changing this forces the creation of a new resource.
- `role_definition_id_or_name` - The ID or name of the role definition to assign to the principal.
- `principal_id` - The ID of the principal to assign the role to.
- `description` - (Optional) The description of the role assignment.
- `skip_service_principal_aad_check` - (Optional) If set to true, skips the Azure Active Directory check for the service principal in the tenant. Defaults to false.
- `condition` - (Optional) The condition which will be used to scope the role assignment.
- `condition_version` - (Optional) The version of the condition syntax. Leave as `null` if you are not using a condition, if you are then valid values are '2.0'.
- `delegated_managed_identity_resource_id` - (Optional) The delegated Azure Resource Id which contains a Managed Identity. Changing this forces a new resource to be created. This field is only used in cross-tenant scenario.
- `principal_type` - (Optional) The type of the `principal_id`. Possible values are `User`, `Group` and `ServicePrincipal`. It is necessary to explicitly set this attribute when creating role assignments if the principal creating the assignment is constrained by ABAC rules that filters on the PrincipalType attribute.

> Note: only set `skip_service_principal_aad_check` to true if you are assigning a role to a service principal.
DESCRIPTION
  nullable    = false

  validation {
    condition = alltrue([
      for _, v in var.role_assignments :
      v.delegated_managed_identity_resource_id == null || can(provider::azapi::parse_resource_id("Microsoft.ManagedIdentity/userAssignedIdentities", v.delegated_managed_identity_resource_id))
    ])
    error_message = "Each `role_assignments[*].delegated_managed_identity_resource_id` must be a valid user-assigned managed identity resource ID, or null."
  }
}

variable "storage" {
  type = list(object({
    identity_client_id = optional(string)
    storage_account_id = string
  }))
  default     = null
  description = <<-DESCRIPTION
 - `identity_client_id` - (Optional) The client ID of the managed identity associated with the storage resource.
 - `storage_account_id` - (Required) Full resource id of a Microsoft.Storage resource.
DESCRIPTION

  validation {
    condition = var.storage == null ? true : alltrue([
      for item in var.storage : can(provider::azapi::parse_resource_id("Microsoft.Storage/storageAccounts", item.storage_account_id))
    ])
    error_message = "Each storage_account_id must be a valid storage account resource ID."
  }
}

variable "tags" {
  type        = map(string)
  default     = null
  description = "(Optional) Tags of the resource."
}

variable "timeouts" {
  type = object({
    create = optional(string)
    delete = optional(string)
    read   = optional(string)
    update = optional(string)
  })
  default     = null
  description = <<-DESCRIPTION
Timeouts for the account, extensions and child modules. Use Go duration strings such as `30m` or `1h`. Defaults to `null` (provider defaults).

Per-item overrides may be supplied through `cognitive_deployments[*].timeouts` and
`rai_policies[*].timeouts`; when set, the per-item value wins for that submodule
instance.

 - `create` - (Defaults to 30 minutes) Used when creating the Cognitive Service or AI Service Account.
 - `delete` - (Defaults to 30 minutes) Used when deleting the Cognitive Service or AI Service Account.
 - `read` - (Defaults to 5 minutes) Used when retrieving the Cognitive Service or AI Service Account.
 - `update` - (Defaults to 30 minutes) Used when updating the Cognitive Service or AI Service Account.
DESCRIPTION
}
