# Phase 5 · Offline media imports and streaming backups

**Development preview. Use disposable files.** Keep the source originals. Device coverage is partial. Independent human review is still outstanding. The [privacy notice](../legal/privacy.md) and [terms](../legal/terms.md) are development drafts awaiting a first-sharing date and review.

## Try the import

1. Run the Vault scheme on an iPhone, iPad or simulator. Create a practice vault and keep its nine words separately. Open **Add your first items** or the plus button.
2. Choose **Photos and videos** for an ordered selection from the system Photos picker, **Files** for individual files, **Folder** for a tree or **Bundled samples** for practice. On hardware, **Private camera** offers **Take photo**, **Record video** with sound and **Record without sound**. If the microphone is unavailable, choose silent recording explicitly. For video, review the encrypted draft, then tap **Use video**, **Retake** or **Cancel**. For offline use, choose items already on the device. Photos or a Files provider may retrieve cloud-only items independently.
3. Check the names, sizes and destination folder. Confirm the batch. Canceling review drops the staged selection. Vault never requests source deletion.
4. Open **Files**. The top bar keeps **Trash**, **Select**, **Search** and the padlock visible while you scroll. Try the Photos, Videos, Audio and Other filters, search, folders and favorites. Open a compatible MP4, MOV or M4V and tap **Play video**. For a compatible local MP3, M4A or WAV, use **Play audio**. For paired items, use the speaker button to mute or unmute before or during **Play Live Photo**. **No audio** means the paired video has no audio track. Muting leaves the original unchanged. In **Folders**, open the imported root and check its subfolders. Lock, reopen and check the same items.
5. **Share → Export to Files** saves unencrypted originals. This can expose names, location and other metadata. The review shows the proposed names. Hidden names and collisions get neutral alternatives. Compare the exported bytes with the inputs using `cmp`. Keep the source until you have checked every item.
6. For an encrypted copy, use **Settings → Backup & restore → Save a backup**. Choose **On My iPhone**, **On My iPad** or an external drive. Test the file on a fresh installation with **Restore a backup**, the nine words and a new pattern. Verify every original, folder and favorite. Keep a separate off-device copy.

The app has no network client, cloud account, sync, telemetry or paid library. The system pickers and destinations run under their own rules. Apple documents [Photos picker selection](https://developer.apple.com/documentation/photokit/selecting-photos-and-videos-in-ios), [temporary file representations](https://developer.apple.com/documentation/foundation/nsitemprovider/loadfilerepresentation%28fortypeidentifier%3Acompletionhandler%3A%29) and [canceling file coordination](https://developer.apple.com/documentation/foundation/nsfilecoordinator/cancel%28%29).

## Browse and edit a photo

Files uses a continuous three-column grid. Tap a photo to see it at its original aspect ratio on the light Vault background. Back and Lock stay in the top corners while the controls are visible. Share, Favorite, Info, Edit (when supported) and Trash have labels. Swipe left or right, use the Previous and Next arrows or tap a thumbnail. In landscape on iPhone, the arrows flank the action bar and the thumbnail strip is hidden to leave room for the image. The thumbnail strip follows the live swipe position, smoothly shifting the active thumbnail’s size and brightness; a cancelled swipe brings it back with the photo. Tap the photo to hide or show the controls. Double-tap near a detail or pinch to zoom, drag to pan, and double-tap again to fit. Swipe down at the fitted size to return to the grid.

On iOS 18 and newer, photos open from their grid tile using the native zoom transition. A downward drag follows the finger and can be cancelled. After paging, dismissal targets the current photo’s tile. The grid keeps its scroll position for visible tiles and brings an offscreen return tile into view. Older iOS versions and Reduce Motion keep the simpler presentation. Horizontal browsing uses stable native page controllers with full viewer previews prepared for the neighboring photos. Showing or hiding controls and rotating the device preserve the current zoom and visible image center, clamped at the image edges.

The header shows the filename or its private label and the current position. The original capture date and time also appear when available and space permits. Info shows dimensions, format, size, capture date and camera details when available. Missing dates are not invented. Hide filenames also hides the date and camera details. Metadata is read in memory from images up to 32 MB.

**Edit** supports rotation, flipping and a centered square crop for single still images. **Save copy** imports a new encrypted PNG at the edited pixel dimensions. The original is unchanged. The copy omits embedded camera and location metadata and appears in the library after returning from the viewer. Editing supports images up to 24 MiB and 20 million pixels. A resulting PNG over 8 MiB is refused before import so a successful copy remains viewable in both the grid and viewer. Animated images, Live Photos and videos are not supported by this editor.

Viewer zoom uses the existing in-memory preview, up to 2,048 pixels on its longest side. Editing separately decodes the original pixels. The viewer keeps the current page and its two neighbors available. Large libraries use a lazy thumbnail strip.

Run `testFullScreenPhotoBrowsing` with bundled samples to check paging, zoom preservation while toggling controls, Info and editing a copy. `testPhotoPagingAndReturnToScrolledLibrary` uses landscape to force scrolling and checks repeated paging, a cancelled downward drag, zoomed panning, Share cancellation, Library and Search returns, and an offscreen return tile. `testPhotoReturnsToNewOffscreenTile` isolates paging across the entire selection and returning to a previously unmounted tile. `testPhotoFilmstripStaysSynchronizedWithPaging` checks thumbnail selection after completed and cancelled swipes, endpoint drags, taps and hiding/showing controls; a synthetic-only recording checks the movement between settled states. For aspect ratio and rotation, seed a disposable simulator with one 9:16 PNG, enable `VAULT_PORTRAIT_REHEARSAL` and run `testPortraitPhotoFitsScreenAndRotates`.

The 2026-12-26 local Photos UI pass reviewed the supplied recording frame by frame. Six image tests and three iPhone 17 simulator UI tests passed, covering browsing, editing and reopening a copy, original retention, import/unlock/recovery/relaunch, and Trash restore and confirmed deletion. The signed Release build passed the offline package checks and was installed in place on the paired iPhone without uninstalling or resetting it. Physical interaction and large-text visual checks remain for the walkthrough. Basic copy editing does not reproduce Apple Photos’ full editor.

The subsequent grid-transition pass passed three focused iPhone 17 simulator UI tests: the offscreen return check, full-screen browsing with zoom-preserving control toggles, and the longer scrolled-Library/Search gesture check. Synthetic-only recordings confirmed native expansion/return and continuous horizontal slides. The final Debug test build and signed Release archive built with Swift warnings treated as errors; development signing and offline package checks passed. The update was installed in place on the paired iPhone. Hardware gesture feel remains for user feedback.

The continuous-filmstrip follow-up passed `testFullScreenPhotoBrowsing` (68.422 s) and `testPhotoFilmstripStaysSynchronizedWithPaging` (61.820 s). A synthetic-only recording was inspected during forward, reverse and cancelled drags to confirm intermediate thumbnail movement, size and brightness. The signed Release archive passed development-signing/offline package checks and was installed over the existing iPhone app; Documents and Library folder timestamps were preserved. Physical feel and VoiceOver interaction remain for user feedback.

The [interface consistency pass](wireframe-function-audit.md) restored the light viewer and one-tap lock, kept paging and the synchronized strip, and verified the in-place iPhone update.

## What happens to the bytes

| Step | Behavior |
| --- | --- |
| Selection | [MediaPicker](../../Vault/MediaPicker.swift) asks for the current representation. Prefer a movie over a static preview for ordinary video. The picker can deliver an edited or converted representation. Exact export means the bytes delivered to Vault. |
| Live Photos | [LivePhotoImport](../../Vault/LivePhotoImport.swift) requests a PHLivePhoto from the selected provider. It uses one matched image and paired video, preferring the original pair. [PhotoKit resource downloads](https://developer.apple.com/documentation/photos/phassetresourcerequestoptions/isnetworkaccessallowed) are disabled. Each part is limited to 64 MiB and staged separately. Missing or ambiguous parts fail the selection. If the provider delivers only a regular image, Vault cannot infer motion. |
| Camera | [CameraCapture](../../Vault/CameraCapture.swift) converts stills to JPEG in memory. [MovieCamera](../../Vault/MovieCamera.swift) records a temporary movie with AVFoundation. Only the sound option requests and connects a microphone. Once recording finishes, Vault opens the file, removes its path and encrypts from the open file before review. Canceling, retaking or locking discards the draft. Vault does not write to Photos. See [recording limits and device checks](device-restore.md). |
| Folder | [FolderImport](../../Vault/FolderImport.swift) takes a coordinated, scoped read of the selected directory. Hidden user files and empty folders are included. Finder metadata such as .DS_Store is skipped. Packages, links, detected cloud placeholders, changed entries or failures abort the whole import. Vault checks the selected root for iCloud status. For local roots it skips repeated provider status calls, while retaining per-entry checks for dataless flags, placeholder names, links, aliases, packages and volume changes. Provider change detection is best effort. A repeated root receives a suffix such as “Trip (2)”. |
| Review | [MediaSource](../../Vault/MediaSource.swift) reads Photos’ temporary file during the callback. Files reads are coordinated and security scoped. Only regular files are accepted. Vault reserves item IDs for the current session and encrypts each original with its own fresh key into a protected temporary file. The full batch must pass before review. |
| Import | [OfflineStore](../../Vault/OfflineStore.swift) rechecks the session and IDs, creates a [hard link](https://developer.apple.com/documentation/Foundation/FileManager/linkItem%28at%3Ato%3A%29) to each encrypted original under a pending marker, then verifies every chunk. Both names refer to the same file. One catalog update publishes the whole batch. The review name is removed after success and kept for retry on a failed save while unlocked. Source files stay in place. A completed commit can survive a late cancellation. The existing restart reconciliation covers incomplete objects. |
| Viewing | [MediaViewer](../../Vault/MediaViewer.swift) serializes image decoding. Static previews cover the first frame of JPEG, PNG, HEIC, HEIF, GIF, WebP and TIFF where supported. Both the grid and viewer accept images up to 50 megapixels and 24 MiB. The output is bounded to 320 or 2,048 pixels. The viewer can render the first page of an unencrypted PDF up to 24 MiB at up to 1,536 pixels and display UTF-8 plain text up to 64 KiB. AVFoundation requests authenticated byte ranges for compatible MP4, MOV, M4V, MP3, M4A and WAV files. Playback depends on the codec. Unsupported files retain details and original export. |
| Explicit original export | [OriginalExport](../../Vault/OriginalExport.swift) creates temporary plaintext copies only after confirmation for selections containing real media. It uses complete file protection and checks session access between chunks. Cancellation or completion discards its working directory. Startup clears leftover transfer directories. A completed handoff to Files cannot be recalled. |

After import, Vault generates small [encrypted previews](../../Vault/ThumbnailFiles.swift) one at a time. Visible photos take priority. Earlier imports and restored photos get previews as you browse. These disposable files stay outside the vault and backups. Locking clears decoded previews and permanent deletion evicts the saved preview. Limited space can prevent cache writes without blocking a successful import.

Allow space for one encrypted selection, the replacement catalog and filesystem metadata. The source app or provider may also use temporary storage. Vault checks free space during staging and again at save. Backup and restore also need a working copy. The local limits are 10,000 items per vault including practice files and Trash, and 256 GiB per ordinary resource. A Live Photo uses one item and two resources. See [storage and recovery](offline-release.md#trash-and-original-checks). These are format ceilings. Device capacity and performance are separate limits. New folders are limited to 256 with paths up to 1,024 UTF-8 bytes. Older vaults outside these folder limits remain readable but cannot be archived by this build.

## Portable archive format 2

New files keep the `.vaultbackup` extension. [BackupFile](../../Vault/BackupFile.swift) accepts both this format and the [Phase 4 sample archive](portable-backups.md). Old format 2 readers with a 128-resource limit cannot restore larger libraries. New backups exclude Trash, including its original bytes and item metadata. Existing backup files are unchanged. The archive version is independent of the product roadmap.

- [StreamingBackup](../../Vault/StreamingBackup.swift) writes a canonical 36-byte identifier, a four-byte format marker, a random 32-byte recovery salt and a sealed 40-byte envelope with the content key and sealed manifest size. It uses the existing nine-word derivation and [VaultCrypto](../../Vault/VaultCrypto.swift) authenticated encryption routines.
- The encrypted manifest holds the sorted resource IDs, lengths and catalog. The catalog includes names, type identifiers, order, folder membership and favorites. Its encoded limit is 16 MiB. Media bytes are processed in 1 MiB chunks with 60 bytes of overhead per chunk. The context includes the authenticated manifest binding, item, length and chunk position. Empty files have manifest entries without data chunks.
- Names, IDs of individual originals and the catalog are encrypted. The external filename, archive ID, format, timestamps and total size are observable. Unlike the padded sample archive, size grows with the originals. There is no newest-copy guarantee.
- Saving checks the active vault’s own words, streams the data and reopens and authenticates every chunk before offering the file to Files. Selection on restore creates a protected local copy of the encrypted archive. Verification checks all resources before pattern selection. Installation reads the authenticated chunks again, encrypts them under fresh local keys and publishes a separate slot after checking both credentials. Existing vaults are never replaced to resolve a conflict.

## Verification and release limits

The [picker tests](../../VaultTests/MediaPickerTests.swift) cover order, callback lifetime, mixed representations, cancellation, unsupported selections and invalid names. The [stream tests](../../VaultTests/StreamingBackupTests.swift) cover a 24 MiB plus 37 byte input, random chunk access, truncation, altered data, incorrect credentials and interrupted writes. [Integration tests](../../VaultTests/BackupRestoreTests.swift) combine the import path, fresh install, cross-chunk reads, duplicate names, zero-length files, original export, and the older reader. They also exercise failures on either side of publication with an existing vault.

A separate GPT-6.3 code review identified provider cancellation, representation choice, folder limits, temporary export cleanup and validation of missing empty files. The implementation now addresses those cases. The follow-up review also caught a regression opening old vaults with oversized folders and fixed a Unicode name edge case in nested imports. Human security review and broader device validation remain open.

### Local validation on Xcode 27.3

| Environment | Observed result |
| --- | --- |
| iPhone 17e and 11-inch iPad Pro simulators, OS 27.2 | Each passed 58 hosted tests and five standard UI tests during implementation. |
| Disposable iPhone 17 Pro simulator, iOS 26.5 | A bundled PNG and a generated silent H.264 test clip went through the system Photos picker. Playback reached the playing state. Files export, reimport, lock and unlock passed. The exported MP4 matched its 1,351,436-byte source exactly. |
| Fresh storage directory and Keychain service on the disposable simulator | The app saved a 2,728,619-byte format 2 archive to On My iPhone. The new store restored one photo and both video entries with the nine words and a new pattern. The restored movie played. No full original or source filename was present in cleartext in the inspected archive. |
| Uninstall and reinstall, iOS 26.5 simulator | A second pass paused the test runner after export, removed only the test app, reinstalled it and checked that its app data container had changed. File selection, nine-word verification, new pattern, the three restored entries and playback passed again. This additional host step was separate from the checked-in test. |
| Generic iOS device | An unsigned Release archive built with Swift warnings as errors. All twelve bundled PNGs matched the repository copies. The executable had no direct CloudKit linkage. This checks the build only. |

During testing, a system picker dismissal reported cancellation even when a file was saved. The final UI uses one active SwiftUI file exporter for the selection and waits for its completion callback. A failed or interrupted handoff still requires checking the destination. The tests use replaceable input only.

### Local rehearsal

Press **⌘U** in Xcode for the regular tests. The optional UI test writes a copy **outside** the vault. Run it only on a disposable, English-language iPhone simulator with no accounts or personal data. Set `SIMULATOR_ID` to that simulator’s identifier. Seed the two newest items with a bundled PNG and an eight-second, silent H.264 test-pattern clip named `Bars.mp4`. Keep the local Files folder empty.

```sh
xcrun simctl addmedia "$SIMULATOR_ID" Vault/Originals/fixture-5.png /path/to/Bars.mp4
xcodebuild -project Vault.xcodeproj -scheme Vault \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO \
  -only-testing:VaultUITests/VaultUITests/testImportPhotoAndVideo \
  OTHER_SWIFT_FLAGS='$(inherited) -DVAULT_MEDIA_REHEARSAL' test
```

Check that the player reaches the playing state. Compare the exported movie with the source before discarding the simulator. Logs and recordings may contain practice words. Never use a personal library or publish raw diagnostics.

## Extended import checks

Xcode 27.3 built an unsigned Release archive. On the iPhone 17e simulator running iOS 27.2, 78 hosted tests passed. The first UI run exposed an unexpected system camera prompt. Resetting its permission interrupted a separate relaunch test. After separating permission checks from the normal UI suite, all six UI tests and nine focused picker tests passed on rerun. The iPad Pro 11-inch simulator passed all 16 restore tests with the large-file flag.

**On one physical iPhone 17 running iOS 27.2.1**, 37 targeted tests passed across the backup, camera, folder, Live Photo and picker suites. The opt-in large file test wrote a synthetic 2 GiB + 37 byte file using 1 MiB blocks. It imported through the Files staging code, saved and verified an encrypted backup, dropped the source store, restored into a separate store with a new pattern, locked and reopened it, then compared every byte. The large test took 56.7 seconds on that phone and 72.8 seconds on the iPad Pro 11-inch simulator. These times include test setup and checks. They do not predict performance on other devices.

The tests use temporary directories and separate Keychain services. They never need personal Photos access or a live recording. The fresh store is on the same device. A separate test verifies that the image, motion, favorite and folder links survive restore, and confirms both unencrypted exports byte for byte. The backup keeps the pair together. **Share → Export to Files** writes two separate files, including any sound or embedded metadata. Importing those as ordinary files does not recreate a Live Photo.

**Simulator picker checks on iOS 26.5.** With camera access denied on the disposable simulator, Vault displayed the failure, returned to import and accepted the bundled samples. Real recording was not attempted. To repeat, deny Vault camera access on a disposable simulator before running VaultUITests/testCancelPrivateCameraThenImport with VAULT_CAMERA_DENIED. The standard suite only opens and cancels the camera chooser to avoid permission changes.

The separate Photos and Files flow picked a PNG and a silent video, played the video, exported it and imported it again. The exported MP4 matched all 1,351,436 source bytes. The app saved a 2,728,619-byte format 2 archive locally and restored into a fresh test store. The restored video played. Files can remember the nested directory selected during the folder test. The export test returns to On My iPhone and confirms the location before saving.

**Nested folder check on iPhone 17 Pro Simulator, iOS 26.5.** The real Files picker selected a local Trip folder containing Bars.mp4, Day/Coast.png and Day/Empty. After review and commit, the test opened the root, saw the photo under Day and navigated to the empty child. To repeat, use those paths with synthetic files on a disposable simulator, enable VAULT_FOLDER_REHEARSAL and run VaultUITests/testImportLocalFolder.

**Live Photo check on iPhone 16e Simulator, iOS 26.5.** A [generated JPEG and silent H.264 movie](../../VaultTests/LivePhotoIntegrationTests.swift) with matching identifiers were accepted by PhotoKit as a Live Photo. A test provider delivered that object to the normal import code. The parts read back from encrypted staging matched their source bytes and PhotoKit recognized the recreated pair. Two decoded video frames differed. The provider substitutes for the picker only. This check does not cover sound or a user's Photos library. Run the LivePhotoIntegrationTests suite with the Swift compilation condition VAULT_LIVE_REHEARSAL on an iOS 26 or newer simulator.

To repeat the large test, use a trusted unlocked test device with a matching local development profile and at least 8 GiB free. Use a shell with DEVICE_ID and DEVELOPMENT_TEAM set locally. Confirm the output includes a passing largeOfflineRoundTrip() result.

~~~sh
xcodebuild -project Vault.xcodeproj -scheme Vault -configuration Debug \
  -destination "platform=iOS,id=$DEVICE_ID" DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" \
  -parallel-testing-enabled NO -only-testing:VaultTests/BackupRestoreTests \
  -only-testing:VaultTests/CameraCaptureTests -only-testing:VaultTests/FolderImportTests \
  -only-testing:VaultTests/LivePhotoImportTests -only-testing:VaultTests/MediaPickerTests \
  OTHER_SWIFT_FLAGS='$(inherited) -DVAULT_LARGE_MEDIA_TESTS' test
~~~

## Phone and tablet restore

The [offline round trip](device-restore.md) moved a backup from an iPad simulator to an iPhone 17 and a new backup back to the simulator. Both restores preserved every resource byte, the folder tree, a favorite and non-silent audio in a PhotoKit pair. This is separate from the earlier large-file and silent Live Photo runs.

## Remaining Phase 5 work

- Check the lenses, microphone prompts, sound, focus, torch, retake, rotation and interruption on physical devices. Interrupted recordings are discarded. Recovery of a complete, interrupted clip into an encrypted pending import is still open.
- Verify real edited Live Photos, speaker output, third-party providers and additional formats. Paired export directly into Photos and still-only conversion are pending.
- Extend large-library tests to a second physical device, including an iPad. Exercise disk exhaustion, locked-device access, process termination, external-drive removal and both directions of a Files restore between two physical devices.
- Test older OS versions, upgrades, real Files providers, accessibility and privacy under interruption. Review the offline privacy and terms drafts before any broader distribution.
