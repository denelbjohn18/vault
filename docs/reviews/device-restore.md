# Offline restore between iPhone and iPad simulator

**Development preview. Use disposable data.** A physical iPhone 17 and a simulated 11-inch iPad Pro exchanged two encrypted backups in a local Xcode 27.3 test. No cloud service, paid account change, personal media library, camera or microphone was used.

## What passed

| Step | Result |
| --- | --- |
| iPad simulator, iPadOS 27.2 | PhotoKit accepted a matched JPEG and a one-second H.264 movie with a short AAC track. A test provider supplied the pair to Vault. Both staged resources matched their source bytes. The vault included the favorite pair, an 8 MiB + 37 byte file and an empty folder at `Trip/Day/Empty`. |
| Physical iPhone 17, iOS 27.2.1 | Restored the iPad backup into a fresh test store alongside an unrelated vault. Locked, reopened and checked the data. Created a new encrypted backup from the restored vault. |
| Return to the iPad simulator | Restored the new backup in another fresh store. The catalog, lengths and every resource byte matched the outbound archive. Both archives were 8,409,514 bytes, with different ciphertext. |

A separate [UI test](../../VaultUITests/VaultUITests.swift) put the phone’s returned archive in **On My iPad** on a fresh iPadOS 26.5 simulator. From the welcome screen it selected the backup in Files, entered the practice words, set a new pattern and opened the restored favorite. It muted the Live Photo, started motion, waited for the play button to return, switched sound back on and locked the vault. It did not play the clip aloud.

Each receiver first tried incorrect words and checked that the files in the existing store were unchanged. Each then verified the archive, installed a separate vault with a new pattern and reopened both vaults. Checks covered folders, favorites, the still and motion link, original bytes and refusal to read after lock. The encrypted player found an audio track. PhotoKit accepted the exported pair and the decoded audio contained non-silent samples. This checks sound preservation without a listening test.

The iPadOS 27.2 simulator also passed 80 standard hosted tests and six UI tests. The fresh iPadOS 26.5 Files test ran separately.

The [hosted tests](../../VaultTests/DeviceTransferTests.swift) use isolated storage directories and Keychain services. Xcode copied only the named practice archives between app caches via the Mac. No Keychain, store directory or unencrypted original moved between devices. The test provider stands in for selecting a Live Photo in Photos.

## Camera and viewer

In **Private camera**, **Record video** asks for camera and microphone access. **Record without sound** only asks for camera access and omits the microphone input. If microphone permission is denied, Vault keeps the mode chooser open. The user chooses whether to switch to silent video. Stills use the system photo camera.

[MovieCamera](../../Vault/MovieCamera.swift) runs session changes away from the main actor and uses the device’s preview and capture angles. See [Apple’s AVCam example](https://developer.apple.com/documentation/avfoundation/avcam-building-a-camera-app) and [rotation coordinator](https://developer.apple.com/documentation/avfoundation/avcapturedevice/rotationcoordinator). Switch lenses before recording. Tap the preview to focus and adjust exposure on supported cameras. A torch control appears on equipped cameras.

**Temporary plaintext exists during recording.** AVFoundation writes into a protected app directory excluded from backup. Vault requests complete file protection on the movie at the start callback. On normal stop it removes the filename while keeping the file open, encrypts in chunks and checks the video and audio tracks before displaying the draft. Preview reads the encrypted copy. **Use video** advances to import review. Confirm import to keep the video. Cancel, retake or leaving the app before import discards the draft. An interrupted recording can be lost. Vault attempts to remove its leftover transfer directory on launch.

[Camera tests](../../VaultTests/CameraCaptureTests.swift) passed on the iPhone, including the file protection attribute on a synthetic file and cleanup after a simulated recording error. The test invokes delegate callbacks directly. The simulator also checked encrypted preview reads with and without audio, an unexpected track configuration, lock and player teardown. Neither check starts a camera session.

## Repeat with practice data

Use a disposable simulator, a trusted unlocked test phone with a working local development profile and an empty private working directory. The media fixture helpers require iOS 26 or later. Use separate derived data directories for each destination. Enable the following flag for **test builds only**. Run one named suite at a time. The order matters.

```sh
xcodebuild -project Vault.xcodeproj -scheme Vault -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -derivedDataPath "$WORK/ipad" -parallel-testing-enabled NO \
  OTHER_SWIFT_FLAGS='$(inherited) -DVAULT_DEVICE_TRANSFER' \
  -only-testing:VaultTests/TransferSenderTests test-without-building
```

1. Run `build-for-testing` with the same flag for each destination and install the test host. For the phone use `platform=iOS,id=$DEVICE_ID`, its own derived data directory and the existing development team. Keep automatic provisioning updates off.
2. In the simulator’s Vault data container, put a short non-silent AAC practice clip under one second at `Library/Caches/VaultTestSound.m4a`. Locate the container with `xcrun simctl get_app_container "$SIMULATOR_ID" com.denelbjohn18.Vault data`. Run `CapturePlaybackTests` and then `TransferSenderTests`.
3. Copy only `Library/Caches/VaultTestOutbound.vaultbackup` to the same relative path on the phone. Use `xcrun devicectl device copy to` with the app data container for `com.denelbjohn18.Vault`. Run `TransferReceiverTests` there.
4. Use `xcrun devicectl device copy from` for `Library/Caches/VaultTestReturn.vaultbackup`. Put it beside the original in the simulator’s cache and run `TransferReturnTests`. Require a passing test for each named suite.
5. For the optional UI test, place a copy of `VaultTestReturn.vaultbackup` at the top level of **On My iPad** in a fresh English-language iPad simulator. Run `-only-testing:VaultUITests/VaultUITests/testRestoreTransferredLivePhotoFromFiles` with the same flag. Discard that simulator afterward.
6. Run `TransferCleanupTests` on both destinations to remove the two named archives and the sound fixture from the test caches. Remove the Mac working copies after any UI checks. Never use personal recovery words, publish raw logs or overwrite an existing archive.

## Checks still needed

- Record a nonprivate scene on actual hardware with and without sound. Check microphone denial, both lenses, rotation, focus, torch, retake, low storage, cancellation, interruption, lock and relaunch. Confirm no Photos copy was created.
- Listen to an original and an edited Live Photo on a phone and tablet. Verify volume, mute, replay, backgrounding and audio routing. A mute setting in the viewer does not remove the original audio.
- Use Files and an offline external drive between a physical iPhone and iPad. Repeat both directions and compare all originals and metadata. Keep [V022, V035, V036 and V072](../backlog.md) open until their full acceptance checks pass. Independent human security review is still pending.
