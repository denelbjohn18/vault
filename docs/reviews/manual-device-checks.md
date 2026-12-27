# Vault on a real device

Use this checklist when the candidate is installed. A GitHub push does not update the phone. These are development checks. Use a disposable vault with replaceable media, never your only copies.

## Before updating an older build

1. Keep the old installation. If it contains anything you need, open each vault in that version. In **Settings → Backup & restore → Save a backup**, enter its nine words and choose **Save encrypted file**. Use a separate connected drive, with a different filename for each copy.
2. Choose **Test a backup**, select the saved file, enter the same words and tap **Run backup test**. Preserve the words separately. For irreplaceable files, verify a full restore on another device before updating. If a test fails or the words are missing, stop and preserve the installation.
3. The new build rewrites the catalog on save. Older builds cannot open the rewritten format. Never uninstall, downgrade or overwrite your last good backup as a test. Restore anything you want to keep from Trash before creating a new backup.

## First pass on one iPhone

Work somewhere private. Use downloaded media, **On My iPhone** or a connected drive. Keep cloud providers out of this run. Airplane Mode with Wi-Fi off is useful for checking that the app works offline. Restore your usual settings afterwards.

1. **Set up.** Tap **Create vault** on Welcome or **Create a vault** on the lock screen. Choose a unique practice pattern. Save and confirm the nine words privately. Tap **Add your first items → Bundled samples**, review and import two. Once inside the library, use **Files → +** for each new import.
2. **Silent recording.** Open **Private camera → Record without sound**. Allow the camera. Tap the red circle, point at a blank wall, clap once, then tap the red square. Play the preview. Expect **No sound**, no clap and no microphone request. Try **Retake**, then **Cancel**. Neither take should appear in Vault or Photos.
3. **Recorded sound.** Choose **Private camera → Record video**. Allow the microphone, record a clap and stop. Check **With sound** and listen at a comfortable volume. Tap **Use video → Import 1 item**. Lock, reopen and play it again. Confirm the picture is upright, the clap is audible and Photos has no extra copy.
4. **Real Live Photo.** Import a downloaded, disposable Live Photo known to contain sound through **+ → Photos and videos**. Open it and tap **Play Live Photo**. Test the speaker button in both states. Expect motion and sound when unmuted and silence when muted. **Share** should review two files and warn about sound. Cancel the export.
5. **Lock and interruption.** During playback, open the app switcher. Check that the preview hides the library and audio stops. Go Home, then reopen and expect the lock screen. Repeat while recording a disposable clip. An unfinished take may be lost. Expect no partial library item, and confirm you can record again.
6. **Recovery and deletion.** Favorite a sample, move it to **Trash**, select it and choose **Restore**. Confirm it is still a favorite. Trash a second throwaway sample. Tap **Delete forever → Cancel** and check it remains. Only for that disposable sample, repeat and choose **Delete permanently**. Reopen the vault and run **Settings → Vault storage → Check originals**. Expect success and only the intended deletion.

## Quick interface check with bundled samples

- In **Files**, scroll the grid. Expect the padlock at the top right, with **Trash**, **Select** and **Search** directly available. Tap the lock once, unlock privately and check that the same samples remain. Repeat from **Folders** and **Settings**. In **Backup & restore**, the padlock appears while the current vault is open. Restore starts from a locked session.
- Open a sample photo. Check the light background, name, position, Back, Lock and the labeled actions. Open **Info** and **Edit**, then close each. In portrait, drag slowly between photos and cancel once. Check that the strip follows the photo. In landscape, check the arrows beside the tools. Swipe down to return to the current tile.
- Try larger text and VoiceOver. Verify that you can reach Lock, navigate between photos, hear item positions and use selection actions while scrolling. Tap once on an immersive photo to reveal the controls.

## Before a release candidate passes

| Check | Try this | Expect |
| --- | --- | --- |
| Camera controls | Take and import a still. Try front and rear video, portrait and landscape, tap to focus and try the rear torch if available. Switch cameras before recording. | Correct orientation, a responsive preview and no unexpected copy in Photos. The torch turns off when leaving. |
| Permission denial | In iOS Settings for Vault, disable the microphone. Try both recording modes. Disable camera access, retry capture, then restore your original permissions. | No silent fallback from the sound mode. Silent recording remains available with camera permission. Denying camera access leaves existing items usable. |
| Privacy controls | Under **Settings → Privacy & locking**, enable **Hide filenames**, **Hide folder covers** and **Hide pattern trail**. Choose **Lock when idle → 1 minute**. Try a local file and a nested folder. Leave the unlocked library untouched for over a minute. | The app masks filenames in review and the library, hides covers and the pattern trail, and locks on idle. Folder names and system pickers can still show names. |
| Capture protection | With practice content only, try opening Vault during iOS screen recording. Repeat with a trusted local mirror if available. Stop capture before entering any secrets. | Vault blocks access when capture is detected. Screenshots can still succeed. Stop the check if content appears. Never record a real vault. |
| Accessible disclosures | Try larger text and VoiceOver. On Welcome open **Privacy and deletion** and **Terms and conditions** separately. Check **Settings → Privacy and deletion** too. Find both support provider addresses, the contact, **View terms**, **Code license**, **Branding policy** and the close button. Check controls in Trash and export review too. | Each link opens the correct document. Text stays readable and controls work without opening a website or losing your place. |
| Switching apps during setup | With disposable words only, tap **Copy words**, switch to a trusted local destination, paste privately and return promptly. Check the app switcher preview. Try again, staying away for over a minute. Repeat from the confirmation field. | The preview hides the words. A quick return shows the same words. After timeout, setup is discarded and first-time users return to Welcome. Leaving from confirmation locks immediately. Never share the words or screenshots. |
| Recovery words | During disposable setup, check **Copy words** and **Generate new words**. For this expiry check, stay inside Vault. Wait over a minute after copying the new set, then enter the saved words manually. After setup lock, choose **Recover**, enter the words and set a different, unused pattern. | The obsolete copy and expired copy are unavailable. Recovery reopens the same files with the new pattern. Never paste words into chat or notes. |
| Local backup | Leave one disposable item in Trash. Save a new encrypted file. Run **Test a backup** once with a single wrong word, then retry with the correct nine after any delay. | Wrong words fail, the correct test passes and the open vault stays intact. Testing alone does not perform a complete restore. |
| Full restore | On a second physical device, use **Restore a backup → Choose backup in Files** from welcome or **Settings → Backup & restore**. Select the file on the drive, enter its words, tap **Verify backup** and set an unused pattern. | A separate vault opens. Inspect the folder tree, favorites, playable clip, Live Photo motion and sound. Check originals. Trash is absent. Verify the source and any other destination vault still open. |

Repeat the [transfer in both directions](device-restore.md) with a large, replaceable video. Test interrupted transfers and low space on a dedicated test device. Never fill a personal phone. Check the signed in-place upgrade, the oldest supported iOS release and a real iPad before offering tablet support. Keep the [signed runtime and independent review](offline-release.md#before-family-distribution) separate from these user checks.

Report only the step number or check name, **pass / fail / skipped**, and a short description of unexpected behavior. Keep patterns, words, filenames, media, screenshots, device identifiers, backups and logs private.
