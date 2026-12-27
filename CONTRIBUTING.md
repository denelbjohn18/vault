# Contributing to Vault

Use [GitHub issues](https://github.com/denelbjohn18/vault/issues) for bugs and feature requests. Check for existing reports first. Discuss changes to the storage format, permissions, dependencies or network access before starting work.

**Report security or privacy concerns [privately](SECURITY.md).** Use disposable data throughout development. Keep private media, patterns, recovery words, backups, signing files, device identifiers and raw logs out of issues and commits.

## Run the project

Open [Vault.xcodeproj](Vault.xcodeproj) in Xcode on a Mac. Choose the **Vault** scheme and an iPhone or iPad simulator. Press **⌘R** to run the app and **⌘U** to run the tests. Use **Bundled samples** in the import screen to try the library without personal files.

| Area | Start here |
| --- | --- |
| Setup, unlocking and session state | [VaultSession](Vault/VaultSession.swift) and [PatternView](Vault/PatternView.swift) |
| Encryption, storage and recovery | [VaultCrypto](Vault/VaultCrypto.swift), [OfflineStore](Vault/OfflineStore.swift) and [RecoveryWords](Vault/RecoveryWords.swift) |
| Import and browsing | [SampleImportView](Vault/SampleImportView.swift), [LibraryView](Vault/LibraryView.swift) and [MediaViewer](Vault/MediaViewer.swift) |
| Backups and exports | [BackupArchive](Vault/BackupArchive.swift), [StreamingBackup](Vault/StreamingBackup.swift) and [ExportReview](Vault/ExportReview.swift) |

## Check your change

- Add a regression test in [VaultTests](VaultTests) or [VaultUITests](VaultUITests) when fixing a bug.
- For changes to packaging or disclosures, run `python3 -B scripts/test_release.py`. To inspect a local device archive, run `python3 -B scripts/check-release.py /path/to/Vault.xcarchive`.
- For changes to storage or recovery, round-trip a sample library through a backup. Check the originals, folders and favorites after restoring.

<details>
<summary>Optional 10,000-file import test</summary>

Use a fresh English-language iPhone simulator. Under **On My iPhone**, make a folder named `Trip` containing `Batch-00` through `Batch-99`. Give each batch 100 consecutive UTF-8 text files, from `Entry-0000.txt` to `Entry-9999.txt` overall. The contents of the last file must be exactly `Synthetic entry 9999`.

Enable `VAULT_SCALE_REHEARSAL` for the UI test build and run `testLargeLibraryThroughFiles`. The test imports the folder, searches for the last file, reopens the vault and checks its item count.

</details>

## Submit a pull request

Work on a branch in your fork. Keep the change focused. Describe the user-visible result, the tests you ran, which simulator or device you used and any gaps in testing. For UI changes, include screenshots using only sample data.

Submit only work you have permission to contribute. Unless you explicitly state otherwise, original code intentionally submitted for inclusion is contributed under section 5 of the [Apache License 2.0](LICENSE). You keep your copyright. Include licenses for third-party work and state the proposed permissions for documentation, artwork or sample media. See the [license scope](docs/legal/notices.md) and [branding policy](BRANDING.md).
