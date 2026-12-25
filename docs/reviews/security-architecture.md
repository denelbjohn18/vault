# Security architecture review • Local storage and recovery

> **Current offline build** · Start with the [release validation record](offline-release.md). The early assessments below predate the optional one-minute clipboard copy, media import, camera, streaming backups, restore rehearsal and idle lock. They are historical evidence. Independent sign-off remains open.

## Candidate review handoff

Record the exact commit, bundle identity, signing configuration and supported OS versions. Use disposable vaults and a separate review device. Record expected behavior, observed behavior, severity, fix and retest for each finding. Keep device identifiers, raw test logs, recovery material and media outside the public repository.

| Review boundary | Where to look | Evidence to require |
| --- | --- | --- |
| Session and access | [VaultSession](../../Vault/VaultSession.swift), [VaultApp](../../Vault/VaultApp.swift), [OfflineStore](../../Vault/OfflineStore.swift) | Lock, loss of protected data, capture and inactivity end access across sheets and pending callbacks. Confirm recovery-word copy expires, regeneration clears stale copies and unrelated clipboard content is preserved. |
| Temporary files and playback | [MediaSource](../../Vault/MediaSource.swift), [MovieCamera](../../Vault/MovieCamera.swift), [MediaViewer](../../Vault/MediaViewer.swift), [OriginalExport](../../Vault/OriginalExport.swift) | Inspect file protection and backup exclusion on hardware. Check camera interruption, cancellation, app switcher, playback termination and cleanup after a process exit. Explicit export copies can outlive the app. |
| Durable data | [StorageFiles](../../Vault/StorageFiles.swift), [StreamResource](../../Vault/StreamResource.swift), [VaultCrypto](../../Vault/VaultCrypto.swift) | Confirm stored keys, version compatibility, publishing and reconciliation meet the intended storage policy. Compare every original before and after a signed upgrade. |
| Trash and damaged originals | [Library](../../Vault/SampleLibrary.swift), [Trash](../../Vault/LibraryView.swift), [export review](../../Vault/ExportReview.swift), [local results](offline-release.md#library-update-checks) | Confirm new backups skip Trash, earlier backups stay intact and interruption preserves unrelated files. With synthetic paired media, check the permanent deletion warning, the remaining part after restore, hidden filenames and the sound warning before export. |
| Backup, restore and rehearsal | [BackupFile](../../Vault/BackupFile.swift), [StreamingBackup](../../Vault/StreamingBackup.swift), [BackupRestoreTests](../../VaultTests/BackupRestoreTests.swift) | Check both supported formats, wrong words, disk pressure, interrupted installation and conflicts. A rehearsal must leave the entire live store and backup unchanged. A real restore must preserve other vaults. |
| Build and distribution | [Release checks](offline-release.md), [publisher checklist](../legal/release-checklist.md) | Match signed entitlements, privacy manifest, permission prompts and actual device behavior to current disclosures. Inspect logs and network activity separately from the static bundle checks. |

## Historical baseline

**Decision — keep personal media disabled.** The first [offline test](../build-plan.md) is to save one synthetic PNG, force quit the app, recover with the words, set a new pattern and export the original bytes offline. A successful round trip demonstrates local recovery only. The words cannot recreate missing files.

This is a design review of the [Phase 1](../phase-1.md) Swift baseline and the proposed bounded store. Source line numbers refer to Phase 1 before replacement of `DemoSession.swift` (Git blob `9545e842`). The [design audit](phase-1-design-audit.md) and [browser demo review](vault-demo-flow-review.md) describe interactions. This review did not test a finished storage implementation, run on hardware or provide independent signoff. All gates below remain open.

The [streaming implementation review](streaming-storage.md) follows this historical assessment. It includes the updated clipboard decision, migration path and physical iPhone evidence.

## Trust boundaries

| Boundary | What can cross it |
| --- | --- |
| Device and app | Trust the signed client, iOS and the device owner during use. A person with an open session can see and export its contents. An observed pattern can be reused. The neutral entry screen hides the library list from casual view. File sizes, timing and slot counts can still be visible in storage. |
| Session and storage | Views receive only the current library and short-lived input. The [store](../architecture.md#boundaries-between-modules) owns keys, verifies records and checks the session before writing. Plaintext exists in process memory while in use. Releasing references cannot guarantee erasure of all copies. |
| Backup and recipients | The proposed scope excludes CloudKit upload, sync and sharing. Future cloud providers may observe account activity, timing and approximate volume. [System backups](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup) are separate. A Files destination may sync the exported plaintext. A future link holder can retain copies. Keep recipient keys independent of owner access and never turn local removal into a remote deletion. |

## Findings in priority order

### P0 • Resolve before relying on persistent saves

1. **A failed save can look successful** (V004, V020). Phase 1 `SampleImportView.swift:46–54` sets the saved count and success state before calling a callback that cannot report failure. `LibraryRoot.swift:28–30,42–45` and `SettingsView.swift:64,83` mutate the live library directly. Serialize writes, validate the destination and stage a candidate without changing visible state. Authenticate and compare the staged contents, commit and reopen before acknowledging success. Preserve the last good copy on failure. If the final state is uncertain, reconcile from disk before retry. [Atomic writing](https://developer.apple.com/documentation/foundation/nsdata/writingoptions/atomic) replaces one file. It cannot transact with Keychain or another file. Keep the bounded sample library in one file per vault or implement the [generation protocol](../storage.md#commit-lock-and-delete).

2. **Loss of the installation salt affects every pattern** (V007–V012). Phase 1 `DemoSession.swift:66–89,123–130` assumes every record is readable. A [device-only, when-unlocked](https://developer.apple.com/documentation/security/ksecattraccessiblewhenunlockedthisdeviceonly) Keychain item does not migrate to another device. Separate lookup from first creation. On [temporary denial](https://developer.apple.com/forums/thread/724013), stop and offer retry. On confirmed absence with existing records, preserve every slot. The phrase envelope must open independently of this salt. Re-enroll only the verified vault, retaining other recovery paths. Until safe re-enrollment exists, explain the limitation and refuse to overwrite. A failed read, unsupported version or damaged catalog must never initialize an empty replacement.

3. **Lock leaves credentials in memory** (V060). Phase 1 `DemoSession.swift:25–54` retains patterns, words and library objects across lock. `VaultApp.swift:9–18,37–45` attempts to shield the window and locks on background. Cover every presentation before the [app-switcher snapshot](https://developer.apple.com/documentation/uikit/preparing-your-ui-to-run-in-the-background). On manual lock, background or [protected-data loss](https://developer.apple.com/documentation/uikit/uiapplication/protecteddatawillbecomeunavailablenotification), invalidate the session, cancel work, dismiss private views and release credentials, keys, decoded images and export documents. Check session identity after suspension and immediately before commit or display. A late unlock must never reopen a closed session.

4. **The viewer can show a sample even when storage has failed** (V021, V037). Phase 1 `LibraryView.swift:181,283,383,402` renders bundled images by ID. Use authenticated stored bytes for viewing and export. Never substitute bundled artwork for an unavailable original. Explain that export releases the unmodified PNG and its metadata to the chosen provider. Handle [completion and cancellation](https://developer.apple.com/documentation/swiftui/view/fileexporter%28ispresented%3Adocument%3Acontenttype%3Adefaultfilename%3Aoncompletion%3Aoncancellation%3A%29) separately. Keep the vault unchanged on both paths. Lock cannot recall bytes already handed off.

### P1 • Resolve before expanding beyond samples

5. **Practice credentials need a replacement policy** (V006, V009–V011). Phase 1 `PatternView.swift:3–14` checks length and uniqueness. Enforce creation rules at the credential boundary while preserving previous unlock encodings. `DemoSession.swift:97–104` shuffles 18 words and `SetupViews.swift:39–62` offers a [systemwide pasteboard](https://developer.apple.com/documentation/uikit/uipasteboard) and self-attestation. Use nine independent, uniformly generated words from a reviewed, versioned list. Require ordered re-entry with fixed normalization and offline storage guidance. Omit clipboard copy, custom phrases and saved-word reveal in this iteration. Clear pending words on cancellation, regeneration or lock. Keep patterns out of navigation and state restoration. Test repeated failures and cooldown across relaunch.

6. **One damaged catalog could block access to every item** (V005, V008, V013–V015). Cap record size, decoded bytes, counts and supported profiles before expensive work. Protect staging and committed files with [complete file protection](https://developer.apple.com/documentation/foundation/nsdata/writingoptions/completefileprotection). Check [backup exclusion](https://developer.apple.com/documentation/foundation/urlresourcevalues/isexcludedfrombackup) for disposable samples after replacement. Revisit backup policy for user documents. Require independent resource verification, partial-damage handling and migration beside the old store before general [media intake](../media.md).

## Proposed local format decisions

Generate a random 32-byte master key per vault and check [random-source status](https://developer.apple.com/documentation/security/secrandomcopybytes%28_%3A_%3A_%3A%29). Keep the 32-byte installation salt in the app’s non-synchronizing Keychain group. Wrap the master key separately using [CommonCrypto PBKDF2-HMAC-SHA512](https://github.com/apple-oss-distributions/CommonCrypto/blob/main/include/CommonKeyDerivation.h) with the [project profiles](../storage.md#key-lifecycle) of 600,000 rounds for the pattern with the installation salt and 800,000 for the phrase with a separate random 16-byte salt. These are proposed parameters pending device measurements. Keep derivation and file operations off the main thread.

Use [CryptoKit AES.GCM](https://developer.apple.com/documentation/cryptokit/aes/gcm/seal%28_%3Ausing%3Anonce%3Aauthenticating%3A%29) with 256-bit keys, fresh nonces, distinct purposes and authenticated version, profile and expected slot identity. Encrypt names, folder membership, settings and original bytes. Verify before decoding. An older authentic copy can still pass authentication. Keep this experimental format distinct from the [proposed chunked format](../storage.md#proposed-version-1-format). Reject newer formats without writing.

## Implementation follow-up

The [offline build](../offline-vault.md) addresses these findings within a bounded, synthetic-only store. The review above records the baseline. The changes below describe the current code.

| Finding | Change and evidence | Still open |
| --- | --- | --- |
| Save integrity | [SampleLibrary](../../Vault/SampleLibrary.swift) waits for [staging, authenticated readback and publication](../../Vault/OfflineStore.swift) before exposing changes. [Store tests](../../VaultTests/OfflineStoreTests.swift) preserve the previous bytes on oversize writes and interrupted recovery. | Real disk exhaustion, crash injection at each filesystem step and orphan cleanup. |
| Lost device salt | Keychain lookup distinguishes absence from unavailability. The missing-salt test covers two vaults, failed enrollment and recovery. | Hardware lock states and reinstall behavior. |
| Session lifetime | [VaultSession](../../Vault/VaultSession.swift) cancels pending access, invalidates the store handle and clears the visible library. The app listens for protected-data loss. | Inspect signed builds for switcher, log and memory exposure. |
| Viewer and export | [LibraryView](../../Vault/LibraryView.swift) renders stored PNG bytes. [Export tests](../../VaultTests/ExportTests.swift) compare the transfer output with a fixed digest of the repository sources. | Validate final provider contents on devices. Metadata removal and tree export remain open. |
| Credential policy | The UI offers strict and relaxed patterns. Generated words require full re-entry and are never copied to the pasteboard by the app. Local delays cover failed recovery. | Independent review of creation policy and recovery. No custom phrase, saved-word display or rotation. |
| Store limits | One encrypted snapshot holds the catalog and resources. A format version, size limits, file protection, backup exclusion and readback checks are in place. | Multiple-slot fault isolation, streaming, rollback, lifecycle and recovery testing. |

## Evidence required for signoff

| Gate | Passing evidence |
| --- | --- |
| Automated | Independent fixtures for both credential routes and [standard vectors](../storage.md#release-gates). Two vaults remain isolated across relaunch, duplicate pattern, wrong words, reset and stale callbacks. Wrong input leaves library contents and access records untouched. After reset the old pattern fails, and the new pattern and phrase still work. Compare source, reopened and exported bytes. Test cancellation, missing salt, damaged records, disk full and termination around each write. Recover either complete generation with no mixed data. |
| Signed devices | On passcode-protected iPhone and iPad, cover minimum and current supported systems. Exercise reboot, device lock during setup, save, recovery and export, switcher snapshots with a sheet open, upgrade and real Files success and cancellation. Inspect logs, test attachments, caches, staging and device backups for unique synthetic markers. Record build, OS, device class, latency, peak memory and results without credentials. |
| Independent review and restore | A separate reviewer checks the final implementation, format, key lifecycle, recovery, failure handling and signed entitlements. Resolve disclosure and data-loss findings with regression tests. Restore onto another device from a verified independent copy and compare every original and folder before recommending irreplaceable media. Apply the separate [release checks](../release.md) before family distribution. |
