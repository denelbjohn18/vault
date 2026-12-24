# Backup, recovery and sharing

**Version 2 proposal** · CloudKit provisioning, iCloud backups and device sync are deferred. Version 1 uses [manual encrypted files](reviews/portable-backups.md) and has no cloud integration.

Give each open vault three independent decisions. **Back up** saves restorable versions. **Sync my devices** merges edits between the owner’s devices and requires backup. **Share a copy** publishes a separately encrypted collection to other people. Turning on one must never silently grant another person access.

## What the reference app documents

Vaultaire describes [default-on encrypted backup](https://vaultaire.app/features/encrypted-icloud-backup/), [same-account device sync](https://vaultaire.app/features/device-sync/) and [signed links to encrypted copies](https://vaultaire.app/features/secure-sharing/). Its [release notes](https://vaultaire.app/whats-new/) describe direct transfers in 2.0, contributions in 2.1 and later repairs to backup migration, folder verification and interrupted uploads. They still list resumable share publishing and deeper sync recovery as work in progress. These are vendor descriptions. The following design defines Vault’s own formats and acceptance criteria.

Vault starts local on iOS 17 or later, with unlimited personal use, no telemetry and no app account. Backup is opt-in per vault. Explain that device storage and iCloud quota still apply. Distinguish Vault’s transfers from system backups, computer copies and exports. Require iOS 26 on both ends for advanced pairing, direct moves and sharing. Keep phrase recovery and personal sync available on older supported devices.

## Save a version the owner can restore

1. **Enroll.** Check the Apple Account, available space and recovery phrase before the first upload. Show the estimated padded size. Keep independent random vault and backup keys. Protect enrolled-device backup access with Argon2id and a device-only Keychain secret. Provide a separate portable PBKDF2 recovery envelope. Neither the pattern alone nor an iCloud sign-in opens a fresh installation. [Vaultaire’s recovery guide](https://vaultaire.app/features/secret-phrase/) explains why a phrase still needs matching encrypted data.
2. **Freeze a consistent revision.** Pin the encrypted index and referenced file versions while new edits continue. Pack the existing 1 MiB encrypted chunks into padded 10 MB cloud parts, keeping per-version file keys separate. Seal parts and the manifest under backup protection with AES-256-GCM. Use random record IDs and [CloudKit assets](https://developer.apple.com/documentation/cloudkit/ckasset) in a private custom zone. Encrypt names, folder relationships, order, thumbnails, Live Photo pairings, integrity checks and any deduplication data. Include decoy parts in the quota estimate. Apple can still observe timing, record counts and sizes.
3. **Publish last.** Journal the revision, pending parts and acknowledgments locally. Reuse verified unchanged parts within this vault. Upload with bounded concurrency, check individual results and validate the manifest’s complete reference set. Publish the current version pointer with a [CloudKit change-tag check](https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation/recordsavepolicy/ifserverrecordunchanged). On conflict, preserve both branches and reconcile. Never replace a newer version blindly. Retain prior verified snapshots and collect only parts unreachable from retained versions, active transfers and restores.
4. **Make progress legible.** Offer Back up now, Wi-Fi by default and explicit cellular permission. Aim for a minute after edits and daily catch-up when iOS permits. Show stage, bytes, speed, estimated time, network, last verified version and actionable wait reasons. Honor retry delays, pause on quota exhaustion and isolate failures between vaults. After lock, let CloudKit finish only ciphertext already handed off. Defer protected file reads until unlock. Persist cancellation across restarts until the owner resumes.

Separate **Clear local backup cache**, **Pause** and **Delete cloud backup**. Cache clearing works offline and preserves the vault. Deletion requires confirmation, stops dependent sync and shows pending status until CloudKit confirms. Preserve local files, peer copies and separate shares.

## Recover without overwriting good data

Offer phrase checks in unlocked settings. On replacement hardware, sign in to the original Apple Account, enter the phrase, choose a verified version and set a fresh local pattern. Reject stale enrollment records after reinstall. Download into encrypted staging with cellular choice, parallelism and a durable checkpoint. Authenticate every part, check nested folders, empty folders, custom order and both components of each Live Photo. Rebuild missing previews. Switch the local index atomically only after verification. If content is damaged, offer an earlier version or a clearly marked partial recovery into a separate location.

A matching pattern never establishes that two vaults belong together. Authorize each source separately before merging. Preview the result and offer a separate restore. Require a distinct destructive confirmation to replace an obsolete cloud backup when its credentials are lost. Preserve conflicting files under distinct names. Treat a missing legacy zone as empty. For a missing active zone, offer a rebuild from verified local data.

Use a restartable migration journal. Record the old revision, target format and last verified part. Copy forward, replay intervening edits, verify the full destination, then switch readers and writers together. Reject incompatible writers and retain the old generation until the new one passes an independent reopen and restore test. Serialize credential changes with publication. Rewrap keys without retransmitting files, verify the new envelope, then retire the previous one. Show pending cloud updates while offline. An old phrase may still open previously copied recovery material.

## Merge changes after time offline

Use [CKSyncEngine](https://developer.apple.com/videos/play/wwdc2023/10188/) separately for private and shared databases. Persist engine state per account and database alongside a durable encrypted change queue. On account change, suspend transfers and quarantine the old queue. Local unlock stays available. On expired sync state, reconcile from a complete snapshot before replaying pending edits.

- Track stable item IDs, unique operation IDs and the changes each device had observed. A deletion covers only versions it saw. Keep concurrent additions and preserve conflicting edits as copies. Use deterministic ordering for simultaneous moves and prevent folder cycles.
- Collapse identical concurrent imports within one vault while preserving intentional duplicates. Keep deletion markers until peers acknowledge them or require stale peers to rejoin from a snapshot. Ask before applying mass removal.
- Show incoming thumbnails with download status. Prioritize tapped items. Queue sealed extension imports while closed and merge on unlock. Show only the participating device count inside the open vault. Disconnect keeps this device’s local copy.

**Duress isolation.** Following [Vaultaire’s documented behavior](https://vaultaire.app/features/duress-mode/), persist isolation before local cleanup. Invalidate outstanding jobs, reject late callbacks and stop background discovery for removed vaults. Never turn the wipe into sync deletions or allow routine cleanup to prune preserved cloud versions. Keep the designated vault operational, clear the trigger, rotate its recovery phrase and queue revocation of shares it created. Restore each removed vault only by explicit phrase recovery. Without surviving data and credentials, recovery can be impossible.

## Add a device or move directly

**Add a device** authorizes another same-account peer. The new device displays a short-lived, single-use QR code binding its public key to the session. The unlocked owner scans it, compares six digits on both screens and approves. Enroll the new device with its own local credential. Reject mismatches, expired sessions and replayed approvals.

**Move to a new device** uses the same approval over local Wi-Fi without iCloud. Explain [local network permission](https://developer.apple.com/documentation/bundleresources/information-property-list/nslocalnetworkusagedescription) at the point of use. Use Network.framework with authenticated TLS, pause competing sync and transfer a pinned encrypted snapshot. Resume verified parts after reauthorization. Reconcile edits made during transfer. Require successful destination verification and a fresh unlock before offering optional source removal. Cancellation leaves the original untouched.

For verified recipient keys, use [Apple’s CryptoKit post-quantum HPKE suite](https://developer.apple.com/videos/play/wwdc2025/314/) with X-Wing, combining ML-KEM-768 and X25519. Wrap transfer or share keys through the framework. Require independent review of identity binding, pairing and downgrade handling before release. Never invent a hybrid construction or silently fall back.

## Give each person a separate copy

From an owned vault with verified recovery, show the collection, recipient, future updates and permissions before publishing. Default to **View only**. Explain that future additions to this vault will also reach recipients. Suggest a dedicated family vault for selected items. Give each invitation fresh encryption keys, a signed versioned manifest and a resumable publication queue. Never include private backup keys, personal credentials or references into private storage.

### Family invitation, recommended

Create a dedicated [CKShare](https://developer.apple.com/documentation/cloudkit/ckshare) for each recipient in a separate owner-controlled zone. Disable public participation and invite their Apple Account as read-only. Handle [invitation acceptance](https://developer.apple.com/documentation/cloudkit/shared-records) through the system and the recipient’s shared database. Verify the recipient device’s public key through a separate QR or trusted exchange before releasing an HPKE-wrapped copy key. A forwarded invitation alone grants no decryption key. Each additional device needs approval. Explain the extra storage cost and account identity exposure.

### Signed link, optional

To match [Vaultaire’s link workflow](https://vaultaire.app/features/secure-sharing/), publish encrypted assets and owner-signed policy and version records through the [CloudKit public database](https://developer.apple.com/documentation/cloudkit/ckdatabase/scope/public). Restrict updates to creators, require sign-in and test deployed roles. Public records can reveal creator associations and consume app resources. Keep the random copy secret and signing key fingerprint in the URL fragment. Use a script-free landing page, suppress app previews and exclude links from logs. Warn that messaging history and clipboard copies can retain secrets. Verify the owner signature and reject revisions older than the most recent one seen on this device.

Anyone holding the intact link can read the copy and subsequent updates. A signature cannot identify the intended recipient. Use CryptoKit ML-DSA for signed manifests after compatibility testing. Reserve hybrid key delivery for verified recipient keys and encrypted contributions. A one-tap bearer link lacks that recipient binding. Offer a separately approved device invitation when hybrid delivery is required.

### Can add, revocation and limits

[CloudKit write access](https://developer.apple.com/documentation/cloudkit/ckshare/participant) also permits destructive edits. Give each contributor a separate writable inbox share. For links, use a separate submission record type with creator-only writes and a revocable submission credential. Encrypt contributions to the owner’s verified public key. Validate permission, size, format and replay status before import. Accept at most 100 MiB per file and 64 pending items per inbox. These checks limit client imports. Public storage abuse still needs a quota and response plan before launch. Defer previews until opened. Show who else will receive accepted items before importing into **Shared additions**. Disable camera capture, original deletion and orphan recovery in received copies.

**Stop adding** closes the inbox while preserving viewing. **Revoke** halts publication immediately, queues participant removal or signed link revocation, and retries offline failures. Require online policy refresh before reopening a received copy and periodically while viewing. Show revocation as pending until CloudKit confirms. Purge keys and caches on confirmed removal. Issue fresh keys for reinvitations. Expiry, local open counts, export restrictions and capture-triggered locking are app controls. They cannot erase saved copies, recall screenshots or control modified clients.

## Release checks

Interrupt every migration and publication stage. Test a clean reinstall, exhausted iCloud quota, offline edits in reversed order, account switching, a duress wipe during upload, interrupted phone transfer and a revoked contributor retrying a pending file. Require intact prior versions, identical merged content and zero unauthorized publications before family rollout.
