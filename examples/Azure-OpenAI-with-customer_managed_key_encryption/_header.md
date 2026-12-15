# Azure OpenAI with a customer-managed key

This example creates a purge-protected Key Vault, a rotating RSA key and a user-assigned identity with get, wrap and unwrap permissions. Azure OpenAI requires the versioned key URI. The identity's client ID selects the encryption identity, and its resource ID attaches it to the account. Soft-deleted vaults remain reserved for the retention period.

The create action returns a specific key version. Vault rotation alone does not repin the account. After rotation, supply the new versioned URI, apply and verify encryption before retiring the previous version.

The example uses the ARM CreateIfNotExist action because ARM does not support deleting individual vault keys. Destroying the dedicated vault removes its keys with it. Do not use this cleanup pattern for a shared vault.
