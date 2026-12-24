# Vault system map

## Version 1 · Offline preview

```mermaid
flowchart LR
  UI["SwiftUI · iPhone and iPad"] --> Session["VaultSession"]
  Session --> Local["OfflineStore · encrypted catalog and originals"]
  Keychain["Keychain · installation salt"] --> Local
  Local -->|Verify vault words and seal| Backup["CryptoKit · portable archive"]
  Backup -->|Save| Files["iOS Files · .vaultbackup"]
  Files -->|Choose file| Verify["Verify nine words and every original"]
  Verify -->|Choose a new pattern| Stage["Stage a separate vault"]
  Stage -->|Verify and publish exclusively| Local
```

See the [restore guide](reviews/portable-backups.md) for format limits and verification steps.

## Target architecture including Version 2

Proposed implementation for iPhone and iPad. Read from top to bottom. Private storage, device sync and sharing have separate permissions. Every outward transfer is an explicit choice. The storage and cryptography decisions still need implementation review.

```mermaid
flowchart TB
  subgraph client["Native client · Swift 6 · SwiftUI · iOS and iPadOS 17+"]
    UI["Neutral entry and scene shield"] --> Auth["5 x 5 pattern or recovery phrase"]
    Auth --> KDF["CommonCrypto PBKDF2-HMAC-SHA512"]
    KC["Device-only Keychain"] --> KDF
    KDF --> Session["Open one vault · revocable session"]
    Session --> Library["Grid, folders, notes and search"]
    Session --> Safety["Lock, decoy and opt-in duress"]
    Safety --> Isolation["End sessions and isolate local removal from sync"]
    Library --> Viewer["AVKit, AVFoundation, ImageIO, PDFKit"]
    Viewer --> Edit["Core Image and video edits"]
    Library --> Export["Review metadata and remove location"]
  end
  subgraph intake["Import and capture"]
    Photos["PhotosPicker, PhotoKit and Files"] --> Stage["Stream and verify imports"]
    Camera["AVFoundation camera"] --> Stage
    Ext["Share Extension, drop and paste"] --> Inbox["Encrypted App Group inbox"]
    Inbox --> Stage
  end
  subgraph local["Local data · Swift actors and iOS Data Protection"]
    Engine["CryptoKit AES-256-GCM and HKDF"]
    Catalog["Encrypted index, thumbnails and revision keys"]
    Store["Authenticated media chunks and journal"]
    Engine --> Catalog
    Engine --> Store
  end
  Session --> Engine
  Library --> Stage
  Stage --> Engine
  Edit --> Engine
  Engine --> Viewer
  Export --> Files["User-selected Photos or Files destination"]
  subgraph owner["Owner only"]
    Backup["Encrypted snapshots and manifests"]
    Enroll["Argon2id and device enrollment secret"] --> Backup
    Backup --> Cloud["Private CloudKit zone and CKAsset"]
    Cloud <--> Sync["CKSyncEngine and offline merge"]
    Sync <--> Peer["Approved same-account device"]
    Cloud --> Restore["Verify in staging before restore"]
    Archive["Encrypted archive in Files"] --> Restore
    Transfer["Local Wi-Fi, QR approval and Network.framework"] --> New["Verified replacement device"]
  end
  KC --> Enroll
  Store --> Backup
  Catalog --> Backup
  Engine --> Archive
  Engine --> Transfer
  Restore --> Engine
  subgraph people["Sharing · iOS 26+ · separate copy keys"]
    Copy["Review selection and create encrypted copy"]
    Copy --> Named["Named read-only CKShare and verified HPKE recipient"]
    Copy --> Link["Optional signed bearer link and public CloudKit records"]
    Named --> Recipient["Recipient app checks policy and decrypts"]
    Link --> Recipient
    Recipient --> Add["Optional isolated contribution inbox"]
    Add --> Review["Owner review before import"]
  end
  Library --> Copy
  Review --> Stage
```

## How to read the boundaries

- **Offline use.** Local unlock, import, viewing and export work without an account. The extension can deposit encrypted files. Opening a collection requires authorization in the main app.
- **Recovery.** Backup is optional. The replacement device needs matching encrypted records and the recovery credential. A portable archive provides a separate offline path.
- **Sharing.** Default to a fixed selection for an approved person. Forwardable links and whole-vault updates require separate consent. Revocation cannot withdraw saved copies.
- **Advanced handoff.** Target iOS 26 for pairing and transfer with CryptoKit hybrid HPKE to verified keys. A bearer link does not identify a recipient.
- **Family edition.** Omit billing, advertising and third-party telemetry.

See [module contracts](architecture.md), [key lifecycle](storage.md), [cloud protocols](cloud.md) and [smaller flow diagrams](flows.md).
