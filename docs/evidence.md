# Evidence and remaining questions

The reference is [Photo Vault - Vaultaire, App Store ID 6758529311](https://apps.apple.com/us/app/photo-vault-vaultaire/id6758529311) from Wraxle LLC. The comparison freezes at [2.7.15, released December 20, 2026](https://vaultaire.app/whats-new/). The earlier 2.7.12 description misses changes to backup migration ordering, interrupted upload recovery, folder verification, iCloud Drive imports and empty clipboard handling.

This plan specifies a separate product. It assumes no reuse of Vaultaire source, assets, trademarks, storage formats, CloudKit containers or credentials. A user brings files through the normal export function of an app they already use. The planned app cannot open Vaultaire's backups or use its recovery sentences.

## What REA could establish

**Observed, static, web only.** Reverse Engineer Anything 7.2.0 analyzed the [published homepage demo script](https://vaultaire.app/assets/build/app.b0ad2c01b0.js) linked from the [homepage](https://vaultaire.app/). The file digest is SHA-256 `b0ad2c01b0daa883279f0f5fcdb9693900f8b8ed9bc1c6dc9a32b87e58586fd2`. The complete local analysis has Evidence ID `ev_449e0d3bbe38b8c46cc50cfb6db994b73a1ff9e6c85aa53fbde572b786166297`. One file of 52,553 bytes parsed, with zero parse failures and incomplete semantic coverage. Raw analysis and third-party files are excluded from this repository.

- **Observation.** REA's static graph contains drawing-path and grid-dot references at line 1, columns 7013 and 7241. Unlocking and vault presentation markers occur at 11173 and 11267. Separate HTML inspection counted 25 dots.
- **Inference.** The demo illustrates the sequence of drawing, waiting and revealing a gallery. Its timed sequence is useful for identifying states. It cannot establish credential processing, unlock latency or the iOS navigation hierarchy.
- **Unknown.** No native IPA, app bundle, matching native runtime recording or production source was supplied or located in the checked app, download and project locations. No native code was run or decompiled. Static website evidence gives no assurance about native encryption, memory handling or network behavior.

## Evidence ledger

| Question | Standing | Basis and use |
| --- | --- | --- |
| What ships? | Answered for public scope | [Store listing](https://apps.apple.com/us/app/photo-vault-vaultaire/id6758529311) and [release notes](https://vaultaire.app/whats-new/) establish published features. Roadmap entries remain proposals. |
| What does one gesture do? | Partly answered | [Pattern behavior](https://vaultaire.app/features/pattern-encryption/) describes strict and relaxed modes and the empty view. Demo evidence supports presentation only. Exact gesture serialization is unknown. |
| Which security technology? | Partly answered | [Security architecture](https://vaultaire.app/features/security-features/) and [recovery](https://vaultaire.app/features/secret-phrase/) describe CommonCrypto, CryptoKit, PBKDF2, Keychain and AES-GCM. Confidence is high for the claim, unverified for the binary. |
| Which user interface stack? | Partly answered | The developer mentions Swift. [Third-party inventory](https://www.whatsthe.app/app.vaultaire.ios) reports SwiftUI and Objective-C. The extent of UIKit or Objective-C and the actual database, conversion engine and package versions are unknown. |
| What crosses devices? | Partly answered | [Backup](https://vaultaire.app/features/encrypted-icloud-backup/), [device sync](https://vaultaire.app/features/device-sync/) and [sharing](https://vaultaire.app/features/secure-sharing/) distinguish three flows. The wire protocol and provider schema remain unknown. |
| What about hidden vaults? | Answered for intended behavior | [Hidden vaults](https://vaultaire.app/features/hidden-vaults/) limits the promise to discreet presentation. [Duress](https://vaultaire.app/features/duress-mode/) specifies local removal with recovery from existing backups. |
| What other services exist? | Answered for disclosures | The [privacy policy](https://vaultaire.app/privacy/) lists StoreKit, Apple AdServices, PostHog and Cloudflare D1 feedback. Website advertising is outside the native rebuild. |
| Is exact parity verified? | Unresolved | No authenticated build or published independent assessment of this implementation was examined. Acceptance tests measure the new app. |

## Resolve the discrepancies

- Prefer the current feature page's key-bearing link for sharing over older store text about a phrase. Never send an owner's recovery phrase to a recipient.
- Treat the separate cloud and local recovery paths as versioned behavior. The vendor describes both PBKDF2 and Argon2id in recovery contexts. Document our own exact mapping and independently test it.
- [Camera documentation](https://vaultaire.app/features/secure-camera/) describes protected temporary movie files. Limit the promise to keeping captures out of Photos and cleaning up temporary data. Flash storage makes physical overwrite guarantees inappropriate.
- [Icon documentation](https://vaultaire.app/features/app-icons/) describes seven utility variants and a separately named shortcut. Keep seven original variants related to this app for clarity and review.

## Next evidence pass

If an authorized, lawfully obtained package becomes available, record its version and digest, inventory the package with REA, then inspect public bundle resources, extension declarations, privacy manifests and frameworks. Record observed, inferred and unresolved fields separately. Use only conventional UI trials with synthetic media on a test device for behavior. Never collect real credentials or family content. Recheck after a version change. No native artifact is needed to start a separate implementation.
