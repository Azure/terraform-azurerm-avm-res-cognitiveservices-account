# Azure OpenAI with a customer-managed key

This example creates a purge-protected Key Vault, a rotating RSA key and a user-assigned identity with get, wrap and unwrap permissions. It supplies the key's versionless URI and the identity's client ID to the account. The identity resource ID is also attached to the account. Soft-deleted vaults remain reserved for the retention period.

The example uses the ARM CreateIfNotExist action because ARM does not support deleting individual vault keys. Destroying the dedicated vault removes its keys with it. Do not use this cleanup pattern for a shared vault.
