variable "ignore_body_changes" {
  type = object({
    cognitiveservices_accounts_deployments = optional(list(string), [])
  })
  default     = {}
  description = "Body-relative dot paths in `cognitiveservices_accounts_deployments` to ignore. Ignored configuration is not sent to Azure. Changes take effect only after apply."
  nullable    = false
}

variable "resource_types" {
  type = object({
    cognitiveservices_accounts_deployments = optional(string, "Microsoft.CognitiveServices/accounts/deployments@2025-06-01")
  })
  default     = {}
  description = "Override `cognitiveservices_accounts_deployments` to select the ARM type and API version for deployments."
  nullable    = false
}
