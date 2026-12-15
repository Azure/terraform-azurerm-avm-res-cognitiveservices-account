variable "ignore_body_changes" {
  type = object({
    cognitiveservices_accounts_rai_policies = optional(list(string), [])
  })
  default     = {}
  description = "Body-relative dot paths in `cognitiveservices_accounts_rai_policies` to ignore. Ignored configuration is not sent to Azure. Changes take effect only after apply."
  nullable    = false
}

variable "resource_types" {
  type = object({
    cognitiveservices_accounts_rai_policies = optional(string, "Microsoft.CognitiveServices/accounts/raiPolicies@2024-10-01")
  })
  default     = {}
  description = "Override `cognitiveservices_accounts_rai_policies` to select the ARM type and API version for raiPolicies."
  nullable    = false
}
