variable "model" {
  type = object({
    format  = string
    name    = string
    version = optional(string)
  })
  description = <<-DESCRIPTION
 - `format`  - (Required) The format of the Cognitive Services Account Deployment model. Common values are `OpenAI` and `Anthropic`.
 - `name`    - (Required) The name of the Cognitive Services Account Deployment model.
 - `version` - (Optional) The version of Cognitive Services Account Deployment model.
DESCRIPTION
  nullable    = false
}

variable "name" {
  type        = string
  description = "(Required) The name of the Cognitive Services Account Deployment. Changing this forces a new resource to be created."
  nullable    = false
}

variable "parent_id" {
  type        = string
  description = "(Required) The resource ID of the parent Cognitive Services Account that owns this deployment."
  nullable    = false

  validation {
    condition     = can(provider::azapi::parse_resource_id("Microsoft.CognitiveServices/accounts", var.parent_id))
    error_message = "`parent_id` must be a Cognitive Services account resource ID."
  }
}

variable "scale" {
  type = object({
    capacity = optional(number, 1)
    family   = optional(string)
    size     = optional(string)
    tier     = optional(string)
    type     = string
  })
  description = <<-DESCRIPTION
 - `type`     - (Required) The name of the SKU.
 - `capacity` - (Optional) Tokens-per-Minute (TPM). Defaults to `1`.
 - `family`   - (Optional) Hardware generation, for the same SKU.
 - `size`     - (Optional) The SKU size.
 - `tier`     - (Optional) Possible values are `Free`, `Basic`, `Standard`, `Premium`, `Enterprise`.
DESCRIPTION
  nullable    = false
}

variable "dynamic_throttling_enabled" {
  type        = bool
  default     = false
  description = "(Optional) Whether dynamic throttling is enabled. Defaults to `false`."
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

variable "location" {
  type        = string
  default     = null
  description = "The Azure region for this module's resources or telemetry deployment."

  validation {
    condition     = !var.enable_telemetry || var.location != null
    error_message = "The location must not be null when telemetry is enabled."
  }
}

variable "lock_id" {
  type        = string
  default     = null
  description = "(Optional) Resource ID used as a mutex to serialize deployment operations. When set, the parent Cognitive Services Account ID is typically used so AzAPI serializes create/update operations across sibling deployments."
}

variable "model_provider_data" {
  type = object({
    organization_name = string
    country_code      = string
    industry          = string
  })
  default     = null
  description = <<-DESCRIPTION
(Optional) Model-provider attestation data required for supported partner-model deployments (for example, Anthropic Claude). Defaults to `null`, in which case `modelProviderData` is omitted from the deployment request. Not required for first-party `OpenAI` deployments.

 - `organization_name` - (Required) The name of the organization accepting the partner model's terms.
 - `country_code`      - (Required) Two-letter country or region code of the organization.
 - `industry`          - (Required) Industry accepted by the provider. Use a lowercase value for Anthropic.

For Anthropic Claude, submitting these values can accept [Marketplace terms](https://learn.microsoft.com/azure/developer/ai/how-to/deploy-claude-foundry#terms-of-use) and incur charges. Only supply accurate values when authorized. These values are stored in Terraform state.
DESCRIPTION

  validation {
    condition = var.model_provider_data == null ? true : try(
      trimspace(var.model_provider_data.organization_name) != "" &&
      can(regex("^[A-Za-z]{2}$", var.model_provider_data.country_code)) &&
      trimspace(var.model_provider_data.industry) != "" &&
      (lower(var.model.format) != "anthropic" || var.model_provider_data.industry == lower(var.model_provider_data.industry)),
      false
    )
    error_message = "Supply an organization name, a two-letter country code and an industry. Anthropic requires a lowercase industry."
  }
}

variable "rai_policy_name" {
  type        = string
  default     = null
  description = "(Optional) The name of the RAI policy associated with the deployment."
}

variable "retry" {
  type = object({
    error_message_regex  = optional(list(string))
    interval_seconds     = optional(number)
    max_interval_seconds = optional(number)
  })
  default     = null
  description = <<DESCRIPTION
Retry configuration applied to the `azapi_resource` managed by this submodule. Defaults to `null` (no custom retry).

- `error_message_regex`  - (Optional) A list of regex patterns matching error messages that trigger a retry.
- `interval_seconds`     - (Optional) Initial interval between retries in seconds.
- `max_interval_seconds` - (Optional) Maximum interval between retries in seconds.

See <https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource#retry> for full semantics.
DESCRIPTION
}

variable "spillover_deployment_name" {
  type        = string
  default     = null
  description = "Name of an existing compatible deployment to receive traffic when this deployment reaches its throughput limit. Provision the target first."

  validation {
    condition     = var.spillover_deployment_name == null ? true : trimspace(var.spillover_deployment_name) != "" && lower(var.spillover_deployment_name) != lower(var.name)
    error_message = "Use the name of a different deployment as the spillover target."
  }
}

variable "tags" {
  type        = map(string)
  default     = null
  description = "(Optional) A mapping of tags to assign to the deployment. Omitted or null tags retain provider defaults; account tags are not inherited."
}

variable "timeouts" {
  type = object({
    create = optional(string)
    delete = optional(string)
    read   = optional(string)
    update = optional(string)
  })
  default     = null
  description = <<DESCRIPTION
Per-operation timeouts for the deployment resource. Defaults to `null` (provider defaults). Each value is a Go duration string (e.g. `30m`, `1h`).
DESCRIPTION
}

variable "version_upgrade_option" {
  type        = string
  default     = "OnceNewDefaultVersionAvailable"
  description = "(Optional) Deployment model version upgrade option. Possible values are `OnceNewDefaultVersionAvailable`, `OnceCurrentVersionExpired`, and `NoAutoUpgrade`. Defaults to `OnceNewDefaultVersionAvailable`."
}
