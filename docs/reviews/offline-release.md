# Offline release checks

**Development build. Keep your originals.** Use disposable files until a signed candidate passes hardware tests, an independent security review and the [publisher checklist](../legal/release-checklist.md). The [build plan](../build-plan.md) separates the offline pilot from connected services.

## Test a backup without installing it

1. Unlock your vault. Choose **Settings → Backup & restore → Test a backup**. Select a downloaded `.vaultbackup` in Files. For a recovery drill, use the copy you intend to keep off the device.
2. Enter the nine words for that file. Choose **Run backup test**. The check authenticates the catalog and every stored file. It restores one file into separate encrypted storage, reads it back and compares its bytes. It prefers a small nonempty file to limit additional space. An empty backup reports that there was no file to restore.
3. Close the result and return to the open vault. No new pattern, Keychain record, backup history or permanent vault is created. Wrong words allow a retry. Damage prevents a success message. Locking cancels the test. Vault drops the temporary copies when finished and attempts to remove leftover working files at next launch.
4. Check the date and contents of your backup separately. An older readable copy can still pass. A rehearsal cannot show that a lost item was ever backed up. Before relying on a backup, complete a [full restore on another device](device-restore.md) and inspect the files.

The check uses the [same archive reader](../../Vault/BackupFile.swift) as restore for formats 1 and 2. [Session tests](../../VaultTests/VaultSessionTests.swift) compare the active store and input archive before and after rehearsal. [Archive tests](../../VaultTests/BackupFileTests.swift) cover empty archives, an empty file, a multi-chunk sample, the older format and damage to a different file.

## Recover files without changing a vault

- **Recover → Rescue files** uses the nine words to open a local catalog read-only. Other damaged vaults can stay on the device. Test the [catalog recovery drill](catalog-rescue.md) on disposable data before release.
- **Restore a backup → Open read-only** verifies the whole archive and lets you select files even when its words already belong to a local vault. Standard restore still refuses duplicate words. Reviewed exports are unencrypted.
- Check both earlier vault formats before and after upgrade. Keep a verified backup on a separate device. Older app versions cannot open a directory with the new catalog companion files.

## Privacy and access

- **Settings → Privacy & locking** offers 1, 2 or 5 minutes of idle time. The default is 2. The preference applies across this installation, like the pattern trail. Filename and folder cover choices belong to each encrypted vault. Earlier catalogs without a cover preference still show their covers. **Hide filenames** also hides both Live Photo filenames during import review. Folder names, system pickers and exported metadata can still reveal information.
- An unfinished unlock attempt clears when the app becomes inactive or the idle limit elapses after the last pattern edit. Late submissions are discarded.
- Touches, key presses and text entry renew the idle timer. Vault does not save input events. Active video recording pauses this timer. Switching apps locks an open vault immediately. Only the screen showing new recovery words can resume unfinished setup for up to one minute, subject to the existing idle limit. Loss of protected data or detected screen capture still ends setup. Keep Vault active during long transfers. An interrupted recording can be lost.
- When iOS reports [scene capture](https://developer.apple.com/documentation/swiftui/environmentvalues/isscenecaptured), Vault hides the main interface and ends the session. Verify actual capture and mirroring behavior on hardware. This feature cannot block screenshots or recall previously captured content.
- **Settings → Offline guide** explains patterns, recovery, moving devices, using a backup, camera drafts and export. An exported original is unencrypted. It can retain metadata. The [draft privacy notice](../legal/privacy.md) and [preview terms](../legal/terms.md) are available offline before setup and in Settings.

## Release upgrade and offline documents

GitHub checks passed for both [c69923a](https://github.com/denelbjohn18/vault/actions/runs/51624098371) and [bbc3891](https://github.com/denelbjohn18/vault/actions/runs/51662861391). A separate local rehearsal upgraded `c69923a` to `bbc3891` on a disposable iPhone 16e simulator running iOS 26.5. Both apps were optimized Release builds. They used the normal Application Support store and Keychain service. Neither app binary contained the debug UI test storage override.

The older app created a vault, imported two samples, saved a favorite, locked, relaunched and changed the pattern through recovery. After the in-place update, the new build unlocked with that pattern and displayed both originals, the saved favorite and the correct export review. It locked again. All three relative file paths and file checksums in the vault store matched the pre-upgrade snapshot. This covers a simulator upgrade with synthetic data. A signed device upgrade remains open.

To repeat, use two temporary source snapshots and a new disposable simulator. In each temporary scheme include only the UI test target for testing. The hosted unit tests require testability, which is disabled in Release. Run `testImportLockUnlockAndRelaunch` on the older build. Compare the paths and checksums under `Library/Application Support/OfflineVaults` before and after running `testOpenUpgradedVault` with `VAULT_UPGRADE_REHEARSAL` on the candidate. Use the same simulator and bundle ID without uninstalling. Keep fixtures, checksums, logs and identifiers private.

The local disclosure reader makes the privacy notice, preview terms, code license and branding policy available from the welcome screen and Settings without opening a browser. See [checking the text in a build](../legal/release-checklist.md#checking-the-text-in-a-build) for the stricter pre-sharing check. The development-signed preview matched both draft documents and the license files. The strict check rejected the unfinished draft, as intended. A disposable copy failed each time a notice, the branding policy, or a code, icon or font license was changed.

A second simulator run verified the [revised drafts](https://github.com/denelbjohn18/vault/commit/e15cdf356743672dcf9a046a7015b33c39b13186) before and after setup. The signed development archive matched both drafts. The package check rejected copies containing either internal publication checklist. This earlier reader hid the two provider policy addresses. The [library update checks](#library-update-checks) cover their presentation.

The combined Files and idle test saved a synthetic backup locally, rehearsed it and restored it in a fresh test store. With **Hide filenames** enabled, selecting that same file for ordinary import showed **Private item 1**. The accessibility tree contained no original filename. The real one-minute timeout dismissed the import review, which stayed closed after unlocking. This test does not check every animation frame or hide names inside the system picker.

The follow-up iPhone 16e simulator run passed all 87 hosted tests across 12 suites. UI checks covered the privacy and terms reader, guide locking, and the combined Files and idle flow. All eight local checks for identity and disclosures passed. The staged source and the working drafts were archived separately to avoid publishing draft changes.

## Trash and original checks

Open an item or choose **Select** in Files, then **Delete → Move to Trash**. Trash is scoped to the unlocked vault. Membership and favorites stay in the encrypted catalog, hidden from active grids, search and new backup files. Restore preserves the original order. There is no automatic expiry. Only **Trash → Delete forever → Delete permanently** releases the selected items’ slots. Existing backups may still contain them. A camera capture can be the only copy.

**Settings → Vault storage → Check originals** reads the encrypted resources in chunks and checks empty files too. A missing or damaged file appears under **Unavailable** or in Trash. A locked session or interrupted scan cannot publish new results. The results are temporary and clear at lock. Recheck after changes. To save an intact component of a damaged Live Photo, open the single item and review **Share → Export surviving file**. It is a plaintext export. Whole-file recovery from a missing original still requires a source or a suitable earlier backup.

The [capacity test](../../VaultTests/BackupRestoreTests.swift) staged 10,000 distinct small text files in one folder. Item 10,001 was refused with the stored files unchanged. After streaming backup, fresh restore and relaunch, the catalog and all 10,000 originals matched. An iPhone 16e simulator on iOS 26.5 took about 6.1 seconds for staging and import, 1.7 seconds for backup, 5.1 seconds for restore, 0.35 seconds for unlock and 7.3 seconds for individual reads. These are one debug run with tiny inputs. A separate catalog test validated 10,000 Live Photo pairs with 20,000 resource IDs. It did not store 10,000 real pairs. Physical-device memory, disk pressure, scrolling, simultaneous transfers and playback still require testing.

A separate `VAULT_SCALE_REHEARSAL` run passed on the iPhone 16e simulator after adjusting folder enumeration. The first attempt exceeded 90 seconds before reaching review. On the final run the test tapped the import button about five seconds after choosing a local tree of 100 subfolders containing 10,000 files. **View folders** was available about six seconds later. It scrolled the grid, searched for the last file, verified the text preview, locked, unlocked and checked that storage reported 10,000 of 10,000. Five targeted folder tests also passed. These timings include UI automation overhead and depend on the provider.

The simulator run passed 94 app tests in 13 suites with `VAULT_LIVE_REHEARSAL` enabled and nine standard UI tests. Coverage included one genuine paired resource made from synthetic inputs, the silent motion track, corrupted and missing resources, intact-part export, PDF first-page rendering, restoration of folder membership and favorites, and both older storage layouts. A failed version 2 write left the original slot intact. The unsigned Release bundle passed content checks. Final disclosure mode rejected the draft as expected.

The [storage review](streaming-storage.md#current-library-format) describes the local format change. Keep a verified backup made by the older build before upgrading. Do not downgrade over a rewritten vault.

## Library update checks

[GitHub Actions on main](https://github.com/denelbjohn18/vault/actions/runs/51749577545) passed for `954ba65` with Xcode 26.6, 93 Swift tests, nine UI tests and eight Python checks. The local follow-up below used Xcode 27.3 and additional tests.

An independent automated source review compared `79ca11b` with `954ba65` for Trash, backup exclusions, recovery, lock behavior and disclosures. It identified two low-severity issues in the changed code. The locations below refer to the reviewed revision. Local commit `b910fd2` addresses both. An independent human assessment of the release candidate remains open.

| Severity | Location (file:line) | Finding |
| --- | --- | --- |
| Low | `Vault/LibraryView.swift:629–631,661–665` | A damaged Live Photo could appear wholly unavailable in Trash. After Check originals identifies a remaining part, the row names the part and the delete confirmation explains how to cancel, restore and save it. |
| Low | `Vault/ExportReview.swift:231–234,258–263`, `Vault/SettingsView.swift:145` | Review omitted the sound warning for a surviving motion file. The single-video warning and guide now mention recorded sound. |

For the candidate at `dacd8b7`, the iPhone 16e simulator on iOS 26.5 passed 95 tests in 13 suites with the synthetic Live Photo integration enabled. The damage test checks both surviving parts, loss of both parts, confirmation without filenames, blocked sharing from Trash and restored video bytes. The 10,000-item round trip passed again.

The iPhone and 11-inch iPad Pro simulators (iOS 26.5 and iPadOS 27.2) both passed the privacy and Trash UI tests. The reader shows both support policy addresses as selectable text without launching a browser. UI tests locate the addresses before setup at large text size and again in Settings at the default size. Verify text selection and VoiceOver on hardware.

The optimized upgrade test started on `79ca11b` with two synthetic originals and a recovered pattern. The candidate read the old vault, reviewed the favorite for export, moved it to Trash, locked and relaunched, restored the favorite, verified both originals and locked again. The two encrypted object paths and bytes matched the pre-upgrade copy. Only the catalog file changed. The first automation attempt looked for Favorites while still in Settings. Returning to Files fixed the test, and a fresh upgrade passed end to end.

The development-signed Release archive passed signature, profile, entitlement, bundle and disclosure-content checks. The final disclosure check correctly rejected the draft. The package check rejected eight changed disposable copies covering a tracking prompt, transport exception, file sharing, missing microphone description, both changed notices, changed manifest and a test marker. The first run missed an appended marker. The checker now reads the executable bytes directly and the repeat passed. Ten Python tests passed. This evidence covers local development signing only.

## Follow-up review of `c69923a`

A separate automated reviewer compared this commit with `75d9f53`. This review covered the changed code, disclosure accuracy and local package checks. It found three low-severity issues. Independent human sign-off remains open. Locations below refer to the reviewed commit.

| Severity | Location (file:line) | Finding |
| --- | --- | --- |
| Low | `Vault/PatternView.swift:38–45` | A late gesture could extend a stale pattern before the timer ran. Taps and drags now check the prior deadline before applying the edit. |
| Low | `Vault/SampleImportView.swift:144`, `Vault/SampleLibrary.swift:70` | Clearing a catalog during dismissal could restore visible filenames. The review stops rendering when locked and a stale library reference hides names. No frame showing a leaked name was observed. |
| Low | `scripts/check-release.py:19–37` | Internal profile consistency alone did not check the intended bundle ID or allowed signer. The verifier now checks the Vault ID and compares the signing certificate with the profile’s certificate list. |

### Follow-up checks

- On the iPad mini simulator running iPadOS 27.2, all 86 hosted tests passed. The new [boundary test](../../VaultTests/PatternTests.swift) covers an edit one second before expiry, a retrace at expiry and a drag after expiry. The [session tests](../../VaultTests/VaultSessionTests.swift) retain the library after locking and check the hidden-name fallback for both prior settings. Restoring into a new session preserves the saved preference. Three UI tests also passed, covering the real one-minute deadline and re-entry, dismissing an import on backgrounding, and access to the notice before and after setup.
- Four offline [identity policy tests](../../scripts/test_release.py) covered an allowed signer, an internally consistent but unrelated application, an unlisted signer and an expired profile. A development-signed Release archive passed using the local profile. On disposable copies the bundle checks rejected an unrelated app ID, altered or missing notice and a changed tracking declaration.
- Each local archive was checked against the exact draft at build time. Editing the notice after compilation caused the working-tree comparison to fail as expected. Rebuild after the legal text is finalized. Development signing does not establish who may publish the app.

### Interrupted transfer cleanup

After the Files test on a disposable iPhone simulator at `c69923a`, the test placed synthetic movie, image and backup markers in a fresh subdirectory of `tmp/VaultTransfers` and a control file alongside that directory. Terminating the app left the three markers present. On relaunch, Vault removed the transfer folder. The control file and all 12 files in the isolated practice stores were byte-for-byte unchanged. This tests cleanup of abandoned files. It does not demonstrate recovery of an interrupted recording or permanent erasure.

### Simulator network observations

During the library update tests, the host sampled the simulator Vault process 203 times across four instances. No IPv4 or IPv6 socket was visible in 92 hosted samples or 111 UI samples during the privacy and Trash flows. These counts describe open file descriptors at sample time. No addresses or packet contents were retained.

During automated iPhone 16e tests on iOS 26.5 at `c69923a`, the host sampled open file descriptor types for the Vault executable in the disposable simulator. The tests canceled a plaintext export, opened the privacy notice, saved an encrypted backup to On My iPhone, tested it, and restored it into a fresh test vault. Both originals appeared. No IPv4 or IPv6 sockets were visible in 283 successful samples across five Vault processes over 210 seconds. One read was unavailable. No addresses or packet contents were retained.

These observations cover a simulator test build only. Sampling can miss short-lived connections and activity delegated to an OS process or provider. The longest gap, including relaunches, was about 7.3 seconds. A signed-device traffic check is still required before distribution.

## Internal review of `75d9f53`

These locations refer to the reviewed commit. The follow-up changes are covered by the checks below. Independent review remains open.

| Severity | Location (file:line) | Finding |
| --- | --- | --- |
| Medium | `Vault/VaultSession.swift:98`, `Vault/PatternView.swift:166–170` | A complete pattern could remain ready to submit on the locked screen. The view now expires its own input, including a check on submission. |
| Medium | `docs/legal/privacy.md:7–15`, `docs/legal/terms.md:5` | The drafts described samples only. The revised notice covers user media, recording, backup, export, retention and deletion. The drafts still need publisher and legal review. |
| Low | `Vault/SampleImportView.swift:397–403` | Import review showed filenames despite the vault preference. The labels now respect that setting without changing the stored originals. |

### What the offline check covers

The follow-up Release archive contains no embedded frameworks or app extensions. The app requests camera and microphone access. It uses the system Photos picker and disables network access when reading Live Photo resources. The project contains no Swift package dependencies. A check of the app’s source and imported symbols found no direct use of URLSession, Network connections, web views, CloudKit or tracking APIs.

This static check cannot show what a provider or the OS does. Before release, observe a disposable signed build during launch, import, backup, restore, export, lock and a failed operation. Use downloaded fixtures and a local Files location. Record whether any traffic originates from the app, distinguish system and provider traffic, and stop distribution if there is an unexplained destination. Retain only a redacted result.

## Observed results

Xcode 27.3, Swift 6, practice data only. The app declares iOS 17 as its minimum. That OS was unavailable on this Mac. Simulator checks cannot establish hardware behavior.

| Check | Result |
| --- | --- |
| iPhone 17, iOS 27.2.1, `75d9f53` | All 42 hosted tests in five selected suites passed with practice data. The development-signed Release build was installed in place and launched. This did not exercise the live camera, microphone, speaker or a stored-data migration. |
| iPhone 17e simulator, iOS 27.2, follow-up | All 85 hosted tests in 12 suites passed, including hidden names for paired and single items. With the actual one-minute setting, an abandoned valid pattern cleared and disabled Unlock. Re-entry succeeded. The privacy notice opened before setup at extra-large text size. It also opened in Settings, where the test reached the confirmed contact and dismissed the notice. |
| Local development archive, follow-up | The signed archive passed signature, profile, entitlement, privacy manifest and bundled notice checks. The unsigned archive passed the default checks, and the signed mode correctly rejected it. A disposable copy failed as expected for each of a missing notice, changed notice and a changed tracking flag. |
| iPhone 16e simulator, iOS 26.5 | The previous app from `c1a1928` created a practice vault and changed its pattern. The `75d9f53` build unlocked it after installation over the old app. Both pictures, the favorite, original export review and lock were checked. |
| Files on the same simulator | Saved to **On My iPhone**, reopened the saved file through Files, ran the backup test, returned to the active library, then restored the file with a new pattern into a different test store. Both original entries were present. |
| iPad Pro 11-inch simulator, iPadOS 27.2 | All 84 hosted tests and seven UI tests passed. These included both archive formats, old catalog compatibility, idle deadlines, recording state and clearing private data after lock. |
| iPhone restore and session checks | All 28 tests in those two suites passed. In the out-of-space test, the file writer reported a simulated disk-full error just before publication. Reopening preserved the existing vault byte for byte and a retry succeeded. The simulator still had free space. |
| One-minute idle limit on iPhone | A swipe inside the guide renewed the timer. The guide stayed visible past the original deadline. Vault locked after the renewed interval, dismissed the sheet and reopened with the same pattern. |
| Generic iOS Release archive | An unsigned build passed with Swift warnings treated as errors. The bundle check passed. On a separate copy the check correctly rejected an added practice backup and then a missing camera usage description. |

## Run the local checks

Use Xcode’s Vault scheme and **⌘U** on a disposable simulator. For the opt-in checks below, enable each named Swift compilation condition only in its separate test build. Use local destinations only. UI test output may include practice words, images and diagnostics. Keep it out of source control.

| Additional check | Setup and expected result |
| --- | --- |
| Files | On an empty English-language iPhone simulator, set `VAULT_FILES_REHEARSAL` and run `VaultUITests/testSaveAndRestoreThroughLocalFiles`. Save to On My iPhone, rehearse, return to the open vault and restore the same archive into a fresh test store. Also enable `VAULT_IDLE_REHEARSAL` to verify hidden filenames through idle lock during import review. |
| Debug upgrade | On a fresh simulator run the previous build’s `testImportLockUnlockAndRelaunch` with the test-only `VAULT_UI_TEST_ID` used by `testOpenUpgradedVault`. Change only the old UI test harness. Install over it, without deleting app data. Enable `VAULT_UPGRADE_REHEARSAL` in the candidate and run `testOpenUpgradedVault`. Check both entries, the favorite, export review, first catalog rewrite, Trash after relaunch, restore and original verification. This uses an isolated test directory and Keychain service. |
| Idle lock | Set `VAULT_IDLE_REHEARSAL` and run `testIdleLockFromGuide`. Choose 1 minute. Interact after 35 seconds and confirm the guide stays open past the original deadline. Wait for the renewed deadline, verify lock and reopen. Also run `testIdleUnlockDraftExpires` for the locked screen. |
| Privacy notice | Run `testOfflinePrivacyNoticeBeforeAndAfterSetup`. Check that the notice loads in the welcome sheet at extra-large text size. Open the terms and return. In Settings also navigate to the code license and branding policy, return to the notice, scroll to the contact, dismiss it and lock. |
| Trash | Run `testTrashRestoreAndConfirmedBatchDeletion`. Cancel the first move, restore a single item, verify originals, select all, cancel the first purge, confirm deletion and reopen the empty vault. |
| 10,000-item interface | Use a fresh English iPhone simulator with an **On My iPhone** folder named **Trip**. Create subfolders **Batch-00** through **Batch-99**, each with 100 consecutive UTF-8 text files. Start at **Entry-0000.txt**, end at **Entry-9999.txt** and use **Synthetic entry 9999** as the last file’s exact content. Enable `VAULT_SCALE_REHEARSAL` and run `testLargeLibraryThroughFiles`. The test selects Trip, reviews and imports the folder, scrolls, searches, opens the last item, locks, reopens and checks capacity. |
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

[The package check](../../scripts/check-release.py) examines the build platform, camera and microphone usage descriptions, backup type, privacy manifest, required API reasons, both disclosures, license files, reserved branding, fixture bytes, direct framework links and test artifacts. For an existing Apple Development archive, run `python3 scripts/check-release.py --development-signed /path/to/Vault.xcarchive` to check the local signature, Vault bundle ID, embedded profile, signer membership, expiry and signed entitlements. Run `python3 -B scripts/test_release.py` to exercise the identity policy with synthetic inputs. This check expects development debugging access. The publishing team, distribution signature, runtime traffic and compliance need separate verification. Remove the temporary build products when finished.

## Before family distribution

Use the [step-by-step device checklist](manual-device-checks.md) with disposable data. Back up the old build before installing an update.

| Area | Outstanding evidence |
| --- | --- |
| iPhone | Test actual recording with and without sound, denial of microphone access, focus, orientation, retake, interruption and cleanup. Listen to a restored Live Photo. Verify blocking during screen recording and mirroring, app-switcher cover, VoiceOver, large text and supported OS versions. |
| Recovery | On two physical devices restore via Files in both directions, including a large video. Check every original, folder, pairing and favorite. Exercise low storage, a signed in-place upgrade and interrupted transfers. Test a physical iPad before offering iPad support. |
| Independent review | Give an independent reviewer the candidate commit and the [storage](streaming-storage.md), [media](media-imports.md) and [backup](portable-backups.md) documentation. Review credential handling, session invalidation, temporary files, authenticated restore, rollback behavior and signed entitlements. Record the reviewer, build, findings, resolutions and retests. No independent sign-off is claimed. |
| Disclosures | The offline privacy and terms drafts cover media, permissions, service providers and temporary files. The privacy mailbox received a test message. Reconcile the [publisher decisions](../legal/release-checklist.md) with the final text, first sharing date and the actual support reply and deletion process. Confirm signed runtime behavior and complete the publisher review before distribution. |
| Distribution | Free Xcode testing stays local. Plan [TestFlight and App Store installation](../release.md#apple-distribution-later) after enrollment. [Apple’s account overview](https://developer.apple.com/help/account/basics/about-your-developer-account) describes personal testing, provisioning and distribution. Never uninstall an existing vault as an upgrade step. |
