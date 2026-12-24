# Application architecture

Use native Swift with SwiftUI scenes and narrowly scoped UIKit adapters. Build with Xcode 27 and Swift 6 language mode, initially targeting iOS and iPadOS 17. Validate availability against the SDK in CI. Keep advanced identity approval, secure sharing and nearby migration behind iOS 26 capability checks. Version 1 uses [local recovery](offline-vault.md) and [portable backup files](reviews/portable-backups.md). All cloud services, account provisioning, sharing and sync described below are Version 2 proposals.

## What to match and what to choose

| Area | Reference evidence | Vault implementation decision |
| --- | --- | --- |
| App | Swift described, SwiftUI and Objective-C reported | SwiftUI, Observation, Swift concurrency, UIKit bridges for system-controlled scenes. Add Objective-C only if a dependency needs it. |
| Local protection | CommonCrypto, CryptoKit, Keychain, AES-256-GCM and PBKDF2 | Keep these technologies. Introduce separate immutable file keys, versioned descriptors and bounded random reads. |
| Storage | Encrypted indexes and file groups, hidden structure | Opaque objects plus authenticated catalog generations. Start file-per-resource. Benchmark sparse 50 MiB packs and compaction before adopting them. No confirmed database dependency. |
| Media | Behaviors documented, internals unknown | PhotosPicker, PhotoKit, ImageIO, Core Image, PDFKit, AVFoundation, AVKit, UniformTypeIdentifiers and Quick Look where safe. |
| Backup and sync | Encrypted CloudKit records, Argon2id | Private custom zones, CKAsset, CKSyncEngine, a reviewed pinned Argon2id implementation. Keep a restorable snapshot independent of synchronization. |
| Handoff | QR, direct Wi-Fi, hybrid protection claim | Network.framework, Bonjour, authenticated channels and CryptoKit HPKE to verified keys. Exact reference suite unknown. |
| Family sharing | Signed link to encrypted public CloudKit records | Retain that explicit option. Recommend participant-only CKShare with independent copy keys and an inbox per contributor. |

The reference is [Vaultaire’s public security description](https://vaultaire.app/features/security-features/). Its native source and binary were not verified. Storage formats and framework choices here are proposals. See [Apple's CryptoKit suite](https://developer.apple.com/documentation/cryptokit/hpke/ciphersuite/xwingmlkem768x25519_sha256_aes_gcm_256) for the proposed verified-recipient route.

## Boundaries between modules

Create one Xcode project with app, Share Extension, unit tests and UI tests. Use a local Swift package with small targets. Keep domain types free of system permissions and user interface state. Put clocks, random byte generation, file access and network services behind testable interfaces. Do not expose raw keys to view models.

| Module | Owns | Contract to enforce |
| --- | --- | --- |
| VaultApp / Design | Scene, layout, navigation and shield | Only accepts redacted status or current-session content. Every scene locks together. |
| Access / KeyStore | Pattern capture, recovery, Keychain and lock events | Issues opaque session handles with a generation. Recheck after each suspension. |
| VaultCore / ObjectStore | Catalog, change history, storage transactions and repair | One writer actor per vault. Concurrent readers pin an immutable revision. |
| Media / Intake | Source permissions, camera, codecs and thumbnails | Stream bytes through authorized readers and writers. Verify before reporting success. |
| InboxExtension | Share sheet and protected pending input | Can deposit ciphertext. Cannot enumerate private vaults or open a catalog. |
| Backup / Sync | Versions, pending uploads, merge and provisioning | Sync applies operations. Backup commits recoverable snapshots. Each can be paused independently subject to the backup prerequisite. |
| Transfer / Sharing | Nearby migration, invited copies and contributions | Issue independent capabilities. Never reuse owner credentials for recipients. |
| Diagnostics | Local health events | Only aggregate job state crosses the boundary. Default builds have no vendor accounts or remote diagnostics. |

## Catalog and jobs

- **Vault generation.** Schema version, opaque identity, revision, settings, root folders, recovery references and encrypted manifest pointer. Keep device-local presentation settings and sync cursors separate from shared state.
- **Item and resource.** Each item has a stable ID, parent, order, kind and current revision. Resources hold roles such as original, motion, preview and playable derivative, plus encrypted lengths, keyed fingerprints and the wrapped content keys. Folders can be empty. Enforce unique parents, no cycles and deterministic conflict names.
- **Job and transaction.** Record intent, destination capability, pinned revision, state, bytes, checkpoint and the last safe error category. Job states are queued, running, waiting, paused, verifying, committed, canceled or failed. Retrying is idempotent. A canceled job stays canceled. No filename, content hash, link or user input enters a public log.
- **Snapshot, peer and invite.** Keep independent versions and retention roots. A sync tombstone never acts as a backup-purge request. A local disconnect and a local duress event are never mirror deletions.

## Launch and lock

Start behind a neutral cover. Reconcile pending transaction markers and protected-data availability without enumerating names. Route only the selected credential into a session. An unknown pattern opens an empty view and cannot mutate the store. Explicit creation requires a repeated credential. Diagnose protected-data loss or verified corruption separately from a blank gallery.

Obscure all windows on loss of focus. Default to immediate lock on background or device lock. Offer optional 1, 2 and 5 minute foreground inactivity timers. Pause playback and invalidate decoded previews and active capabilities on lock. Allow the system to finish only encrypted payloads already handed off. Defer new protected reads until unlock. Never require secret recovery on a background task. Run sensitive cryptography and file reads off the UI thread. iOS scheduling is best effort.
