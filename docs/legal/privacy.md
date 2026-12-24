# Vault privacy and deletion

**Draft for the sample preview.** This describes the app built from this repository. A modified copy may behave differently.

## What stays on your device

Vault works without a Vault account. It has no advertising, tracking or analytics service. The app does not send your library to its developer. The preview uses sample pictures included in the app. Their original copies are public.

Vault encrypts its saved copies, folder names, favorites and vault preferences. Your pattern and recovery words help unlock the keys. Vault keeps a random device-specific value in Apple’s Keychain. It stores the setting for hiding the pattern trail and recovery retry delays in app preferences. File sizes, counts and change times may be visible to someone inspecting storage.

## When information can leave Vault

- **Copy words** puts your words on this device’s clipboard for up to a minute. Anything you paste them into can keep a copy.
- **Save encrypted file** gives an encrypted backup to the location you choose. Its filename, size and date can be visible. Anyone with that file and its nine words can open it.
- **Export to Files** saves an ordinary image with any embedded details intact. The app you choose or your storage provider may keep, share or sync it.
- Apple may handle diagnostics according to your device settings. Reporting a problem publicly on GitHub makes what you post visible to others. Never post recovery words, backups or personal photos.

## How long copies last and how to remove them

Vault keeps its local library until you delete the app. Locking it hides the library and ends access. It does not erase files. Before deleting the app, verify that you can restore any backup you need. Choose **Delete App** rather than offloading it to remove app data. Keychain entries can survive app deletion.

Remove exported photos and backups separately in Files, on external drives and in any provider that copied them. Check Recently Deleted and provider retention settings. Removing local data does not recall copies held elsewhere. Vault cannot promise permanent erasure from storage hardware.

**Before public distribution** the publisher must identify the responsible party and provide a monitored private contact for privacy requests. This draft has no public support address yet.
