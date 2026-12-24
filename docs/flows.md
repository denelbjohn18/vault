# Decision diagrams

## Version 1 · Recover access or restore from Files

```mermaid
flowchart TD
    Start[Recover] --> Source{Is the local vault intact?}
    Source -->|Yes| Words[Verify local recovery words]
    Words --> Reset[Reset pattern for this vault]
    Source -->|No| File[Choose an encrypted backup in Files]
    File --> Verify[Check nine words, catalog and every original]
    Verify -->|Valid| Pattern[Choose and confirm a new pattern]
    Verify -->|Invalid| Stop[Stop and keep existing vaults]
    Pattern -->|Conflict| Stop
    Pattern -->|Available| Stage[Stage a new encrypted vault]
    Stage -->|Verified| Commit[Publish new vault exclusively]
    Stage -->|Interrupted| Discard[Clean up known pending files on restart]
```

The [backup guide](reviews/portable-backups.md) explains the sample limits and what to do if a file is unreadable.

## Version 2 · Cloud backup, device sync and sharing

```mermaid
flowchart TD
    A[One open vault] --> B[Save a backup]
    A --> C[Add my device]
    A --> D[Share selected items]
    B --> E[Private CloudKit snapshot]
    E --> F[Verified restore to staging]
    C --> G[Same Apple Account plus approval or phrase]
    G --> H[Independent local credential and edits]
    D --> I[Copy encrypted under fresh keys]
    I --> J[Invited device or explicit bearer link]
    J --> K[Optional contribution inbox]
```

A relative receives no other vaults. A person who installed the app receives no data until invited. A device move is a fourth, local network action that requires an unlocked source and a verified destination.

## Proposed Version 2 access and recovery

```mermaid
flowchart LR
    P[Pattern and device salt] --> L[Local PBKDF2 wrapper]
    R[Phrase and recovery salt] --> E[Recovery PBKDF2 wrapper]
    Q[Pattern and enrollment secret] --> A[Argon2id access wrapper]
    L --> K[Independent vault and backup keys]
    E --> K
    A --> K
    K --> M[Authenticate catalog]
    M --> O[Per-resource keys]
    O --> F[Authenticated local chunks]
    K --> S[Encrypted backup manifest and parts]
```

Every route requires its corresponding sealed envelope. A phrase by itself cannot reconstruct missing files. Only the original enrolled device has the enrollment secret. On a fresh device, use a verified recovery route and create a new local wrapper.

## Source cleanup is a separate decision

```mermaid
flowchart TD
    A[Choose source] --> B[Stage encrypted revision]
    B --> C{All resources verified?}
    C -->|No| D[Keep source and prior revision]
    C -->|Yes| E[Commit and reopen]
    E --> F{Original bytes and identity confirmed?}
    F -->|No| G[Keep both copies]
    F -->|Yes| H{User requests source removal?}
    H -->|No| G
    H -->|Yes| I[Ask source provider]
    I --> J[Report actual outcome]
```

The app never treats a reduced-quality derivative, partial Live Photo or canceled operation as sufficient reason to delete an original. Verify a second recovery path before removing an only copy.
