# Vault privacy and deletion

**Draft for the offline development preview.** Use replaceable files. Vault is made by an independent developer in India. The publisher’s legal name and the effective date are pending.

## What stays on your device

Vault works without an account. The app has no developer server, analytics, advertising or tracking. Vault does not send the developer your files, patterns, recovery words or activity. It has no automatic cloud backup or device sync.

Vault encrypts the copies it saves, including their names, folder structure, favorites and per-vault display settings. Someone inspecting device storage may still see file counts, sizes and change times. The practice pictures bundled with the app are public.

Your pattern or nine recovery words can unlock a vault. Vault stores a random device-specific value in the device’s Keychain. The idle timeout, pattern-trail preference and retry delay information are separate app preferences. Vault detects activity to reset the idle timer without saving what you typed or touched.

## Photos, files and folders

Vault receives items you select in the system pickers. A folder import can include hidden files and subfolders. A Live Photo includes its image, motion and any recorded sound. Files can contain location, camera and other metadata. Importing leaves the source copies where they were.

**Hide filenames** replaces names in import review and the library. Folder names can still appear. System pickers can show original names.

Photos and Files providers can download items or sync destinations under their own settings. To stay offline, select downloaded items and use a local folder or a connected drive. A provider may supply an edited or converted copy.

## Camera and microphone

Vault asks for camera access when you choose a capture mode. Only video with sound requests microphone access. You can choose **Record without sound** instead. To change permissions, use the device’s Settings app.

Vault handles stills in memory. Video is temporarily recorded as an unencrypted movie in a protected app folder excluded from device backup. After recording stops, Vault removes the filename and encrypts the clip before review. Confirm import to keep it. Canceling, retaking or leaving before import can discard it. Vault does not add a copy to Photos.

## Recovery, backups and export

**Copy words** places the words on the device clipboard for up to one minute. After setup, the copy can remain until it expires even if Vault locks. Anything you paste them into can keep them. Keep the words separate from the device and backup.

**Save encrypted file** sends an encrypted archive to the Files location you choose. Its name, size and date may be visible. Anyone with the file and its nine words can open it. Changing the local pattern does not invalidate an existing backup.

**Test a backup** and **Restore a backup** use a temporary encrypted copy. The test verifies all the files and restores one in encrypted temporary storage if a file is available. It discards the test copy. A confirmed restore creates a separate local vault.

**Export to Files** creates unencrypted copies. They can include original names, location, sound and embedded details. A Live Photo exports as two files. Hiding a filename in Vault does not remove embedded metadata. Anyone with access to the exported files can read them.

## Locking and removal

Locking hides the library and ends access in Vault. It does not erase your files. Vault locks when it detects screen recording or mirroring. This cannot prevent screenshots or undo a capture.

Vault uses temporary storage for imports, playback preparation, backups and exports. Camera recordings and confirmed original exports can have temporary plaintext copies. Vault tries to remove temporary files after use and clears leftover transfer folders at launch. A crash or device interruption can delay cleanup.

This preview has no per-item deletion control. To remove all local vaults, first verify your backups and recovery words on another device. **Delete App** removes the local app data. Offloading keeps that data. Keychain entries may remain. Vault cannot guarantee permanent erasure from storage hardware.

Remove originals, exported files and backups separately wherever they were saved or synced. Check Recently Deleted and provider retention settings. Vault cannot recall copies someone else holds.

## Diagnostics and contact

Email **vault@denelbjohn.in** for privacy questions or to request deletion of support correspondence. Vault cannot access or delete files on your device remotely. If you email the developer, the developer and mail providers receive your address and message. The support retention period is still under review.

Apple may handle diagnostics according to your device settings. Public issues are visible to everyone. Never send private files, words, patterns, backups, device identifiers or raw logs, even by email.
