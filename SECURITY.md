# Security at Vault

## Report a concern privately

Email [vault@denelbjohn.in](mailto:vault@denelbjohn.in) with the subject **Vault security report**. Keep sensitive details out of public issues, discussions, pull requests and commit messages. The [privacy policy](docs/legal/privacy.md) explains how support email is handled.

Include the app version or commit, OS version, device model, a description of the impact and steps to reproduce the issue with disposable sample data on a device you control.

**Never send patterns, recovery words, media, vaults, backups, device identifiers, signing material or complete logs.** If more information is needed, agree on a safe way to share it first.

## Scope of the preview

Vault is a development preview. No production release is supported yet. Independent security review is pending. Use replaceable files and keep your originals.

- Each vault has its own randomly generated key. Its pattern or nine recovery words can grant access. The app does not offer a device-passcode fallback.
- The unlock screen does not list vaults. File counts, sizes and timestamps can still be visible in device storage.
- Imports leave the source files in place. Exports are unencrypted, and a Files provider may sync them. Screenshots can capture visible content.
- A backup and its recovery words remain usable after a pattern change. Keep them separate.

For implementation details, start with [key handling](Vault/VaultCrypto.swift), [local storage](Vault/OfflineStore.swift), [media encryption](Vault/StreamResource.swift) and [backups](Vault/BackupArchive.swift).
