<p align="center">
  <img src="Vault/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="88" alt="Vault app icon">
</p>

<h1 align="center">Vault</h1>
<p align="center"><strong>One pattern opens your photo library. A different pattern opens a different library.</strong></p>
<p align="center">iPhone and iPad · Works offline · No Vault account</p>

Vault gives you separate, encrypted photo libraries on the same device. Draw your pattern to open one. Switch away and Vault locks when it goes into the background. Want a backup? Save an encrypted file somewhere you choose.

> **Try it with sample photos.** This preview comes with 12 pictures. You can also [try imports](docs/reviews/media-imports.md) using replaceable photos, videos and files. Use a practice pattern and keep sensitive material out of the preview while independent security testing is pending.

<p align="center">
  <img src="docs/design/vault-ui/screens/01-welcome.png" width="30%" alt="Welcome to Vault">
  <img src="docs/design/vault-ui/screens/02-create-pattern.png" width="30%" alt="A grid of dots for drawing your own pattern">
  <img src="docs/design/vault-ui/screens/13-files.png" width="30%" alt="A photo library with filters and a grid of sample photos">
</p>
<p align="center"><em>Design previews of setup, your pattern and the library. The running app may look a little different.</em></p>

## Why use Vault?

[Apple’s Hidden album](https://support.apple.com/en-us/104987) is handy for keeping pictures out of your main photo feed. Vault is for people who want **separate libraries with their own keys**.

Imagine keeping surprise birthday plans in one library and a travel journal in another. Open the travel journal and you see just that trip. There’s no list of other vaults on the unlock screen.

- **A separate lock for each library.** You choose a pattern for each vault. Its photos, folder names and favorites are encrypted together under that vault’s protection.
- **A backup you can carry.** Save one vault to a file on an external drive. Restore it with its nine recovery words, even without the original phone.
- **Room to check for yourself.** The [code](Vault) and [security review](docs/reviews/streaming-storage.md) are public. You can see what’s been tested and what still needs work.

## Try it in five minutes

1. Tap **Create vault**. Connect at least eight neighboring dots, turning twice. Draw the same pattern again.
2. Tap **Copy words**. Save all nine words in order somewhere private, away from the backup. Tap **Continue** and enter them again to finish setup.
3. Tap **Add your first items**. Choose **Bundled samples** and pick two photos. Tap the heart on one photo and put it in a folder.
4. Tap **Lock now**. Draw your pattern again. Your folder and favorite should be right where you left them.

## Organize files

In **Files**, tap **Select**, choose items, then tap **Move to folder**. Choose a folder or create one. In **Folders**, use the menu on a folder to rename or delete it. Deleting a folder removes its subfolders too. Files stay in the vault, and items in Trash stay there.

## Recover a deleted item

Open an item and choose **Delete**, or use **Select** for several items. Confirm **Move to Trash**. To undo it, open **Files → Trash**, select the items and tap **Restore**. Favorites are preserved. Items return to their original folders if those folders still exist.

Trash stays encrypted and counts toward the 10,000-item limit. A Live Photo counts once. **Delete forever** removes both the photo and its motion from this vault after confirmation. Vault leaves the sources in Photos or Files, earlier backups and exported copies alone.

If an original won’t open, try **Settings → Vault storage → Check originals**. Review flagged items under **Unavailable** in Files. If one half of a Live Photo is intact, open the item and choose **Share** to review that file. Keep older backups until you’ve checked the results.

## Save a backup or take a photo out?

| I want to… | Choose | What I get |
| --- | --- | --- |
| Keep a whole vault safe | **Settings → Backup & restore → Save a backup** | A locked `.vaultbackup` file with active items, folders and favorites. Trash is excluded. Enter the nine words when asked. |
| Check a saved backup | **Settings → Backup & restore → Test a backup** | Vault checks every file and compares a temporary restore of one file. Your open vault and backup stay unchanged. |
| Use one picture in another app | **Share → Export to Files** | An **unencrypted** copy. A Live Photo produces a still and a video. Anyone with access to those files can open them. |

Choose **On My iPhone** or **On My iPad** to keep a copy local. A folder in Files may sync through its provider. If your only backup is on your phone, losing the phone can mean losing both copies.

Open **Privacy and deletion** before setup or in **Settings** to read about permissions, temporary files, exports and removing your data. Select **View terms** for the preview terms, code license and branding policy. **Code license → Credits & licenses** includes the Vault attribution and third-party notices. All documents are available offline.

**Need help offline?** Open **Offline guide** at the bottom of **Settings**. In **Privacy & locking**, you can hide filenames and folder covers for this vault. The pattern trail and idle timer apply to all vaults on this device. Choose 1, 2 or 5 minutes of inactivity before Vault locks. The default is 2 minutes. Switching apps locks an open vault immediately. During setup you can switch apps from the screen showing your new recovery words and return within one minute, subject to the idle limit.

**Need a new pattern?** Choose **Settings → Change pattern**. Vault locks immediately. Enter this vault’s nine recovery words and confirm your new pattern. If you’re already locked out, tap **Recover** on the lock screen. Vault only shows them during setup.

**Starting on another device?** Tap **Restore a backup**, choose the file in Files, enter the words and tap **Verify backup**. Set a new pattern. Vault restores a separate library and leaves existing vaults in place. [Walk through a practice restore](docs/reviews/portable-backups.md).

**The words alone can’t bring back deleted photos.** Anyone with both the backup and the words can open that copy. Changing your pattern won’t change a backup you already saved.

## Get the preview

You’ll need a Mac with Xcode to run this project. You can try it on a simulated iPhone or iPad without connecting a device.

1. On GitHub, choose **Code → Download ZIP** and unzip the folder.
2. Open [Vault.xcodeproj](Vault.xcodeproj) in Xcode. Choose **Vault** and an iPhone or iPad simulator at the top.
3. Press **⌘R** to run. Press **⌘U** to run the automated tests.

[Privacy and deletion](docs/legal/privacy.md) · [Preview terms](docs/legal/terms.md) · [Credits and licenses](docs/legal/notices.md)

## License

Vault’s code is open source under the [Apache License 2.0](LICENSE). You can build on it, change it and sell your own app. Use your own name, logo and characters for your release. The [Vault brand and mascots](BRANDING.md) are reserved separately. See the [folder-by-folder license scope](docs/legal/notices.md) and [project attribution](NOTICE).

<details>
<summary><strong>For contributors and reviewers</strong></summary>

Read [CONTRIBUTING.md](CONTRIBUTING.md), check the [changelog](CHANGELOG.md), and use [SECURITY.md](SECURITY.md) for private security reports. Start with the [offline guide](docs/offline-vault.md) or [test a backup](docs/reviews/portable-backups.md). Include the relevant [checklist item](docs/backlog.md) and steps to reproduce your results. Use the bundled samples. Keep private pictures, recovery words, device identifiers and signing materials out of issues and commits.

| Explore | Guides |
| --- | --- |
| Design | [Approved handoff](docs/design/vault-ui/README.md) · [Screen browser](docs/design/vault-ui/index.html) · [Interactive tour](docs/design/vault-ui/tour.html) · [Screen map](docs/design/vault-ui/manifest.json) · [iPad concept](docs/design/tablet.png) · [Design history](docs/design.md) |
| Engineering | [Build plan](docs/build-plan.md) · [System diagram](docs/system.md) · [Architecture](docs/architecture.md) · [Flows](docs/flows.md) · [Storage](docs/storage.md) · [Media](docs/media.md) |
| Reviews | [Design audit](docs/reviews/phase-1-design-audit.md) · [Security architecture](docs/reviews/security-architecture.md) · [Export limits](docs/reviews/offline-export.md) · [Release checklist](docs/release.md) · [Compliance checklist](docs/legal/release-checklist.md) |

</details>
