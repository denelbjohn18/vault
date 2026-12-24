# Offline release checks

**Development build. Keep your originals.** Use disposable files until a signed candidate passes hardware tests, an independent security review and the [publisher checklist](../legal/release-checklist.md). The [build plan](../build-plan.md) separates the offline pilot from connected services.

## Test a backup without installing it

1. Unlock your vault. Choose **Settings → Backup & restore → Test a backup**. Select a downloaded `.vaultbackup` in Files. For a recovery drill, use the copy you intend to keep off the device.
2. Enter the nine words for that file. Choose **Run backup test**. The check authenticates the catalog and every stored file. It restores one file into separate encrypted storage, reads it back and compares its bytes. It prefers a small nonempty file to limit additional space. An empty backup reports that there was no file to restore.
3. Close the result and return to the open vault. No new pattern, Keychain record, backup history or permanent vault is created. Wrong words allow a retry. Damage prevents a success message. Locking cancels the test. Vault drops the temporary copies when finished and attempts to remove leftover working files at next launch.
4. Check the date and contents of your backup separately. An older readable copy can still pass. A rehearsal cannot show that a lost item was ever backed up. Before relying on a backup, complete a [full restore on another device](device-restore.md) and inspect the files.

The check uses the [same archive reader](../../Vault/BackupFile.swift) as restore for formats 1 and 2. [Session tests](../../VaultTests/VaultSessionTests.swift) compare the active store and input archive before and after rehearsal. [Archive tests](../../VaultTests/BackupFileTests.swift) cover empty archives, an empty file, a multi-chunk sample, the older format and damage to a different file.

## Privacy and access

- **Settings → Privacy & locking** offers 1, 2 or 5 minutes of idle time. The default is 2. The preference applies across this installation, like the pattern trail. Filename and folder cover choices belong to each encrypted vault. Earlier catalogs without a cover preference still show their covers.
- Touches, key presses and text entry renew the idle timer. Vault does not save input events. Active video recording pauses this timer. Leaving the app or losing access to protected device data still locks it. Keep Vault active during long transfers. An interrupted recording can be lost.
- When iOS reports [scene capture](https://developer.apple.com/documentation/swiftui/environmentvalues/isscenecaptured), Vault hides the main interface and ends the session. Verify actual capture and mirroring behavior on hardware. This feature cannot block screenshots or recall previously captured content.
- **Settings → Offline guide** explains patterns, recovery, moving devices, using a backup, camera drafts and export. An exported original is unencrypted. It can retain metadata. The current legal drafts describe an earlier, sample-only build. See the disclosure changes below.

## Observed results

Xcode 27.3, Swift 6, practice data only. The app declares iOS 17 as its minimum. That OS was unavailable on this Mac. Simulator checks cannot establish hardware behavior.

| Check | Result |
| --- | --- |
| iPhone 16e simulator, iOS 26.5 | The previous app from `c1a1928` created a practice vault and changed its pattern. The new build unlocked it after installation over the old app. Both pictures, the favorite, original export review and lock were checked. |
| Files on the same simulator | Saved to **On My iPhone**, reopened the saved file through Files, ran the backup test, returned to the active library, then restored the file with a new pattern into a different test store. Both original entries were present. |
| iPad Pro 11-inch simulator, iPadOS 27.2 | All 84 hosted tests and seven UI tests passed. These included both archive formats, old catalog compatibility, idle deadlines, recording state and clearing private data after lock. |
| iPhone restore and session checks | All 28 tests in those two suites passed. In the out-of-space test, the file writer reported a simulated disk-full error just before publication. Reopening preserved the existing vault byte for byte and a retry succeeded. The simulator still had free space. |
| One-minute idle limit on iPhone | A swipe inside the guide renewed the timer. The guide stayed visible past the original deadline. Vault locked after the renewed interval, dismissed the sheet and reopened with the same pattern. |
| Generic iOS Release archive | An unsigned build passed with Swift warnings treated as errors. The bundle check passed. On a separate copy the check correctly rejected an added practice backup and then a missing camera usage description. |

## Run the local checks

Use Xcode’s Vault scheme and **⌘U** on a disposable simulator. For the opt-in checks below, enable each named Swift compilation condition only in its separate test build. Use local destinations only. UI test output may include practice words, images and diagnostics. Keep it out of source control.

| Additional check | Setup and expected result |
| --- | --- |
| Files | On an empty English-language iPhone simulator, set `VAULT_FILES_REHEARSAL` and run `VaultUITests/testSaveAndRestoreThroughLocalFiles`. Save to On My iPhone, rehearse, return to the open vault and restore the same archive into a fresh test store. |
| Upgrade | On a fresh simulator run the previous build’s `testImportLockUnlockAndRelaunch` with the test-only `VAULT_UI_TEST_ID` used by `testOpenUpgradedVault`. Change only the old UI test harness. Install over it, without deleting app data. Enable `VAULT_UPGRADE_REHEARSAL` in the candidate and run `testOpenUpgradedVault`. Check both entries, the favorite, export review and lock. This uses an isolated test directory and Keychain service. |
| Idle lock | Set `VAULT_IDLE_REHEARSAL` and run `testIdleLockFromGuide`. Choose 1 minute. Interact after 35 seconds and confirm the guide stays open past the original deadline. Wait for the renewed deadline, verify lock and reopen. |
| Storage failures | Run `OfflineStoreTests` and `BackupRestoreTests`. An injected out-of-space error before publication must leave the prior library readable. Relaunch, retry and compare originals. Also test real low storage on a dedicated device before release. |

For an unsigned package check, choose a new working directory outside the repository. Run from the repository root.

```sh
work=$(mktemp -d)
xcodebuild -project Vault.xcodeproj -scheme Vault -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$work/build" \
  -archivePath "$work/Vault.xcarchive" CODE_SIGNING_ALLOWED=NO \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES archive
python3 scripts/check-release.py "$work/Vault.xcarchive"
```

[The package check](../../scripts/check-release.py) examines the build platform, camera and microphone usage descriptions, backup type, privacy manifest, fixture bytes, direct framework links and test artifacts. It cannot certify an app’s network behavior, signing, protection of user data or compliance. Remove the temporary build products when finished.

## Before family distribution

| Area | Outstanding evidence |
| --- | --- |
| iPhone | Test actual recording with and without sound, denial of microphone access, focus, orientation, retake, interruption and cleanup. Listen to a restored Live Photo. Verify blocking during screen recording and mirroring, app-switcher cover, VoiceOver, large text and supported OS versions. |
| Recovery | On two physical devices restore via Files in both directions, including a large video. Check every original, folder, pairing and favorite. Exercise low storage, a signed in-place upgrade and interrupted transfers. Test a physical iPad before offering iPad support. |
| Independent review | Give an independent reviewer the candidate commit and the [storage](streaming-storage.md), [media](media-imports.md) and [backup](portable-backups.md) documentation. Review credential handling, session invalidation, temporary files, authenticated restore, rollback behavior and signed entitlements. Record the reviewer, build, findings, resolutions and retests. No independent sign-off is claimed. |
| Disclosures | Reconcile the sample-only drafts with Photos and Files providers, camera and optional microphone, temporary movie plaintext, local idle preferences, unencrypted exports including Live Photo audio, backup metadata, deletion and retention. Supply publisher and private contact details. Confirm the signed build’s data flows and complete the publisher review. |
| Distribution | Free Xcode testing stays local. Choose a signing and distribution route separately. [Apple’s account overview](https://developer.apple.com/help/account/basics/about-your-developer-account) describes personal testing, provisioning and distribution. Never uninstall an existing vault as an upgrade step. |
