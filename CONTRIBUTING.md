# Contributing to Vault

Use [GitHub issues](https://github.com/denelbjohn18/vault/issues) for bugs and feature requests. Check for existing reports first. Discuss changes to the storage format, permissions, dependencies or network access before starting work.

**Report security or privacy concerns [privately](SECURITY.md).** Use disposable data throughout development. Keep private media, patterns, recovery words, backups, signing files, device identifiers and raw logs out of issues and commits.

## Run the project

Open [Vault.xcodeproj](Vault.xcodeproj) in Xcode on a Mac. Choose the **Vault** scheme and an iPhone or iPad simulator. Press **⌘R** to run the app. Use **Bundled samples** in the import screen to try the library without personal files.

| Area | Start here |
| --- | --- |
| Setup, unlocking and session state | [VaultSession](Vault/VaultSession.swift) and [PatternView](Vault/PatternView.swift) |
| Encryption, storage and recovery | [VaultCrypto](Vault/VaultCrypto.swift), [OfflineStore](Vault/OfflineStore.swift) and [RecoveryWords](Vault/RecoveryWords.swift) |
| Import and browsing | [SampleImportView](Vault/SampleImportView.swift), [LibraryView](Vault/LibraryView.swift) and [MediaViewer](Vault/MediaViewer.swift) |
| Backups and exports | [BackupArchive](Vault/BackupArchive.swift), [StreamingBackup](Vault/StreamingBackup.swift) and [ExportReview](Vault/ExportReview.swift) |

## Check your change

- Build and run the app on a simulator. For a bug fix, reproduce the original issue and verify the fix with the same steps.
- For storage or recovery changes, back up a sample library and restore it. Check that the originals, folders and favorites match.
- For packaging or disclosure changes, inspect a local device archive with `python3 -B scripts/check-release.py /path/to/Vault.xcarchive`.

## Submit a pull request

Work on a branch in your fork. Keep the change focused. Describe what changed for users, how you verified it, which simulator or device you used and what remains unchecked. For UI changes, include screenshots using only sample data.

Submit only work you have permission to contribute. Unless you explicitly state otherwise, original code intentionally submitted for inclusion is contributed under section 5 of the [Apache License 2.0](LICENSE). You keep your copyright. Include licenses for third-party work and state the proposed permissions for documentation, artwork or sample media. See the [license scope](docs/legal/notices.md) and [branding policy](BRANDING.md).
