# Phase 4 · Portable encrypted backups

This page covers an earlier sample-only milestone. See the [Phase 5 implementation and test guide](media-imports.md) for selected Photos and Files imports, original export and streaming backups.

**Use the bundled samples only.** Version 1 can save one complete sample vault to a file and restore it without the original installation, an Apple account or a server. The file and the nine recovery words together grant access to that snapshot. Keep them separate. A copy kept only on the phone can be lost with the phone.

This previews [V072 and the local verification step of V043](../backlog.md). The separate in-app practice restore in V071 is still planned.

## Try a restore

1. Create a practice vault. Record its nine words, import two samples, mark a favorite and create a folder.
2. Open **Settings → Backup & restore → Save a backup**. Enter the current vault’s nine words. Choose **Save encrypted file** and select **On My iPhone**, **On My iPad** or an external drive. Files providers can sync selected folders independently. Use a distinct filename for each version.
3. Keep the `.vaultbackup` file. Files accepting a save does not establish that a destination will remain readable. Copy the file off the device and test it before relying on it. **Share → Export to Files** separately saves unencrypted PNGs.
4. On a fresh test installation choose **Restore a backup** on Welcome. If another vault exists, use **Recover → Restore a backup** on the lock screen. Starting a restore locks any open vault.
5. Tap **Choose backup in Files**. If Recents is empty, open Browse and navigate to the file. Enter the nine words used at backup time. Tap **Verify backup**, draw a new pattern twice, then check the folder, order and favorite. Lock, relaunch and unlock with the new pattern.
6. Export each restored sample and compare it with the [bundled originals](../../Vault/Originals) using the [offline guide](../offline-vault.md). Reopen any unrelated local vault and check its contents as well.

A local pattern reset requires the nine words and an intact local vault. Restoring after data loss requires both the file and its words. A changed pattern cannot revoke access to a backup already saved. The app does not identify the newest copy, merge versions, recover lost words or rotate a saved file’s credentials.

## Failure behavior

| Event | Expected outcome |
| --- | --- |
| Wrong words during save | No file is offered. The words must belong to the currently open vault. |
| Wrong words at restore or unreadable key envelope | No vault is created. Check the words and try another copy if necessary. |
| Truncation, altered payload, unsupported version or invalid catalog | Reject the entire archive before publishing a vault. Keep the source file. |
| Pattern already in use | Pick a different pattern. No existing vault is replaced. |
| Words already in use | Installing a duplicate stops. In current builds, choose **Open read-only** to [rescue selected files](catalog-rescue.md) on the same device. |
| Cancel or lock | Discard pending selection and ignore late picker callbacks. A file already handed to Files may remain there. |
| Interrupted local restore | Before publication, discard known pending objects and the staging file on next discovery. After publication, keep the complete vault. Preserve unrecognized files and block new enrollment when cleanup is unresolved. |

## Format and implementation

- [BackupFile](../../Vault/BackupFile.swift) declares the Files type `com.denelbjohn18.vault.backup`. A file is exactly 10,000,036 bytes. It starts with a 36-byte uppercase UUID followed by a 10,000,000-byte archive. The extension, filename, time, size, format version, salts and random ID are visible. The file carries no pattern, recovery words or installation salt.
- [BackupArchive](../../Vault/BackupArchive.swift) uses a 128-byte header. It contains a four-byte format marker, a fresh 32-byte salt and the sealed 32-byte random content key. [VaultCrypto](../../Vault/VaultCrypto.swift) derives the wrapping key using the existing nine-word profile with PBKDF2-HMAC-SHA512 at 800,000 rounds. It uses HKDF-SHA256 and CryptoKit AES-256-GCM for each seal. The key envelope authenticates the ID and prefix. The payload authenticates the entire header.
- The encrypted payload contains a binary property list catalog and twelve original slots in ID order. Each field has a four-byte big-endian length. An absent original has zero length. Remaining bytes are authenticated zero padding. The app checks membership, order, favorites and folder references, then compares every included PNG with the frozen Version 1 bundle. A legacy backup preview setting is cleared on export.
- Limits are 64 KiB of encoded catalog, 256 folders, 1,024 UTF-8 bytes per folder name and 128 KiB per original. Local edits can exceed the archive limits. Export then fails without offering a partial file. This bounded in-memory format needs a streaming successor before real photos, videos and paired resources. Preserve the reader and the twelve original PNGs. [Export tests](../../VaultTests/ExportTests.swift) pin the bytes with a combined digest.
- [OfflineStore](../../Vault/OfflineStore.swift) serializes access and verifies the archive in memory before export. It checks the full file again at installation, rejects credential collisions, generates new local keys and stages new encrypted originals. The app verifies the staged data and both local access routes. A single exclusive rename publishes a separate slot under the session guard. [StorageFiles](../../Vault/StorageFiles.swift) distinguishes interrupted restores from committed slots. A late cancellation can leave a complete new vault. Power-loss durability remains unverified.

## Independent code review

A separate GPT-6.3 reviewer inspected the implementation and regression tests in read-only passes. The final pass confirmed that both reported issues were addressed. This review supplies engineering feedback. Qualified independent human review remains a release gate.

| Finding | Change and evidence |
| --- | --- |
| A canceled picker could retain words, and late callbacks could reach another restore | [BackupView](../../Vault/BackupViews.swift) asks for the file first, clears input and handles cancellation explicitly. [VaultSession](../../Vault/VaultSession.swift) checks a per-request ID and clears it on lock. Pending file coordination is canceled. [Session tests](../../VaultTests/VaultSessionTests.swift) exercise stale results and lock. |
| Leftover unmarked data could block access to healthy vaults | Discovery preserves the unresolved directory and allows healthy siblings to unlock. It refuses new enrollment while the damage remains. [Restore tests](../../VaultTests/BackupRestoreTests.swift) verify both behaviors. |

A separate hardening change checks the originating session before releasing a reviewed plaintext PNG. Reads also check that the saved slot still matches the open session. Once bytes have been handed to another application, Vault cannot recall them. No guarantee is made about memory erasure. See Apple’s [Files picker completion behavior](https://developer.apple.com/documentation/swiftui/view/fileimporter%28ispresented%3Aallowedcontenttypes%3Aoncompletion%3A%29) and [canceling file coordination](https://developer.apple.com/documentation/foundation/nsfilecoordinator/cancel%28%29).

## Test evidence

The [archive tests](../../VaultTests/BackupArchiveTests.swift) cover all twelve originals, metadata, format limits and altered files. The [file tests](../../VaultTests/BackupFileTests.swift) check the type’s byte representation, file length and identifier binding. Restore tests discard a synthetic source installation and its Keychain record, install into an independent store, compare every restored original byte for byte and verify a different salt, different ciphertext and a new pattern. Failure tests compare existing vault files before and after wrong words, corruption, credential conflicts and an injected interruption. A retry must preserve the unrelated vault. A separate test recreates both kinds of cleanup marker just after publication and checks that reopening preserves the committed originals.

Run the standard suite with **⌘U**. The additional local Files test is opt-in because it saves a file outside the app container. Use only a new, disposable English-language iPhone simulator with no accounts, providers or existing archives. In the project directory, substitute its simulator identifier below. Test logs and screenshots can contain generated practice credentials. Keep them private and discard the simulator after testing.

```sh
xcodebuild -project Vault.xcodeproj -scheme Vault \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO \
  -only-testing:VaultUITests/VaultUITests/testSaveAndRestoreThroughLocalFiles \
  OTHER_SWIFT_FLAGS='$(inherited) -DVAULT_FILES_REHEARSAL' test
```

The [opt-in UI test](../../VaultUITests/VaultUITests.swift) saves to On My iPhone, terminates the app and relaunches with a new store, defaults and Keychain service. It chooses the archive through the system picker and checks both restored photos. It opens the same archive read-only, locks and checks that the restored pattern still works. It leaves the app installed.

### Local validation with Xcode 27.3

| Environment | Tests passed |
| --- | --- |
| iPhone 17 Pro simulator, iOS 26.5 | 6 UI tests including the opt-in Files round trip |
| iPhone 17e simulator, iOS 27.2 | 45 hosted tests and 5 standard UI tests |
| 11-inch iPad Pro simulator, iPadOS 27.2 | 45 hosted tests and 5 standard UI tests |

The first iPad UI run attempted to open a photo while the import cover was still closing. The test now waits for the photo to be tappable. Files cancellation also follows the picker’s navigation back to Browse when needed.

- On a disposable iPhone 17 Pro simulator running iOS 26.5, the Files picker saved a 10,000,036-byte encrypted file. The UI test opened it through Browse and showed both restored photos under the replacement pattern. Three Files exports had distinct IDs and the expected size and version. Checks found no complete original PNG, binary plist marker or selected photo label in cleartext.
- A second run used a temporary copy of the test harness to pause between termination and relaunch. The host uninstalled and reinstalled the app on that simulator and confirmed the data container had changed. The same Files selection, verification, new pattern and two-photo checks passed. A fresh Keychain service was used independently of uninstall behavior. This procedure is deliberately outside the ordinary test suite.
- An unsigned Release archive for generic iOS built with Swift warnings treated as errors. The archived file type and extension matched. All twelve bundled PNGs matched the checked-in originals byte for byte. The executable had no direct CloudKit dependency or simulator test switches.

## Still required before release

Repeat on a physical iPhone and iPad, including the oldest supported OS. Exercise device lock, provider interruption, disconnected external storage, real disk pressure, reboot, updates from older archives and privacy in signed builds. Compare every resource on separate hardware. Arrange qualified independent review and resolve findings. [Version 2](../build-plan.md) separately covers iCloud, device sync and provisioning.
