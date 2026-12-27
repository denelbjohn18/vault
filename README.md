<p align="center">
  <img src="Vault/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="80" alt="Vault app icon">
</p>

<h1 align="center">Vault</h1>

<p align="center">
  Encrypted photo, video and file libraries for iPhone and iPad.<br>
  Works offline · No account · No tracking
</p>

**Each pattern opens a different library.** You can keep trip photos in one vault and travel documents in another. Draw the photo pattern and you’ll see just the photos. The unlock screen doesn’t list your other vaults, and your device passcode can’t substitute for a vault pattern.

<p align="center">
  <img src="docs/screenshots/welcome.png" width="30%" alt="Vault welcome screen with options to create a vault or restore a backup">
  <img src="docs/screenshots/pattern.png" width="30%" alt="A practice pattern connecting eight dots on the five-by-five grid">
  <img src="docs/screenshots/library.png" width="30%" alt="Vault library with twelve illustrated samples and controls for search, folders and locking">
</p>

> **Development preview** · Use the bundled samples or files you can replace. Independent security review is pending. Keep your originals.

## Run Vault

You’ll need a Mac with Xcode and an iPhone or iPad simulator. The app uses Swift 6 and targets iOS and iPadOS 17 or later.

```sh
git clone https://github.com/denelbjohn18/vault.git
cd vault
open Vault.xcodeproj
```

Choose the **Vault** scheme, select a simulator and press **⌘R**. You can also [download the source ZIP](https://github.com/denelbjohn18/vault/archive/refs/heads/main.zip) and open `Vault.xcodeproj` directly.

## Try two vaults

1. Tap **Create vault**. With the default settings, connect at least eight adjacent dots and make two turns. Confirm your pattern.
2. Save the nine recovery words in order and confirm them. Vault shows them only during setup.
3. Choose **Add your first items → Bundled samples** and import a few pictures.
4. Tap the padlock, then **Create a vault**. Set a different pattern, save the new recovery words and import different samples.
5. Lock again, draw the first pattern and tap **Unlock**. Only the first set of pictures appears.

## Privacy and recovery

Vault encrypts files and library details on the device with AES-256-GCM. Each vault has its own key. Switching apps locks the open vault. You can adjust the idle timer in **Settings → Privacy & locking**.

| Action | What happens |
| --- | --- |
| Import from Photos or Files | Vault encrypts a copy. The original stays in its source app. |
| Share → Export to Files | The exported copy is **unencrypted** and may include location data. |
| Settings → Backup & restore | Save an encrypted `.vaultbackup` file or test one without changing the open vault. New backups exclude Trash. |
| Recover | Use the vault’s nine words to reset a forgotten pattern or rescue files in read-only mode. |

**Keep your backup and recovery words separate.** Anyone with both can open the backup. If you lose your device, the words alone can’t bring back your files. For step-by-step help, open **Settings → Offline guide**.

## Project

[Contributing](CONTRIBUTING.md) · [Security and private reporting](SECURITY.md) · [Privacy and deletion](docs/legal/privacy.md) · [Preview terms](docs/legal/terms.md)

Vault’s code is licensed under [Apache 2.0](LICENSE). The [Vault name, icon and mascots](BRANDING.md) are reserved separately. See [NOTICE](NOTICE) and [third-party credits](docs/legal/notices.md).
