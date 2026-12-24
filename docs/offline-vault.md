# Offline storage milestone

**Use bundled samples only.** The build saves local encrypted vaults across launches. The format is experimental and has no migration or backup path. A reset, app deletion or device loss can remove the only copy. Never reuse credentials from another app.

## Try recovery and export

1. Start **Vault** in the iPhone simulator with **⌘R**. Choose **Begin** or **Create a vault**. Draw a new pattern twice. Strict mode requires at least eight adjacent dots and two direction changes. Relaxed mode permits jumps and requires six dots and one turn. Unlock accepts either enrolled sequence.
2. Write all nine generated words down in order. Continue and type them from the written copy. A mismatch leaves setup uncommitted. Back lets you review the original words or generate replacements. The app does not copy the phrase to the clipboard.
3. Choose local storage. The backup option previews a preference only. Import two synthetic PNGs, mark one as a favorite, and try creating a folder. Terminate the process, then run it again.
4. Choose **Recover** on the lock screen. Enter all nine words, draw a different pattern and repeat it. The current library should reopen with the same favorites and folders. Lock and try the previous pattern. An unknown pattern offers an empty state and requires a separate, explicit creation step.
5. Open a file and tap **Share**, or select multiple files and tap **Share selection**. Review the PNGs, metadata and destination warning. Choose **Export to Files** and a local folder. The exported copies are unencrypted. Compare against the corresponding [originals](../Vault/Originals). For example, compare Sample-10.png to fixture-10.png with the command below.

```sh
cmp Vault/Originals/fixture-10.png /path/to/Sample-10.png
```

## Access and recovery decisions

| Situation | Behavior |
| --- | --- |
| Setup or reset is interrupted | Lock clears pending input. A submitted save may already have committed. On restart only a complete published record is opened. |
| Words are entered differently | [Normalization](../Vault/VaultCrypto.swift) applies NFC, lowercase and single spaces. The order and word count still matter. Three unsuccessful recovery attempts start a ten-second app delay. Further failures increase the delay up to five minutes. The delay survives relaunch and is only a local UI control. |
| Device salt is missing | Normal unlock and new creation over an existing store stop. A verified phrase can authorize a fresh device salt and new pattern. Other vaults using the lost salt still require their own recovery words. A temporarily unavailable Keychain is reported separately. |
| Words are lost | There is no redisplay, custom phrase, remote reset or phrase rotation. Keep a written copy. A pattern reset here requires the phrase. Words alone cannot restore deleted files. |
| App goes into the background | The app covers the inactive window, invalidates access, clears the visible library on lock and rejects stale work. Protected-data loss also locks the session. No claim of memory erasure or screenshot prevention is made. |

[RecoveryWords.swift](../Vault/RecoveryWords.swift) samples nine times independently from the [EFF long word list](https://www.eff.org/dice) using system randomness and rejection sampling. A repeated word is valid. The selection space is 7,776⁹, about 116 bits for generated phrases. The original [EFF file](https://www.eff.org/files/2016/07/18/eff_large_wordlist.txt) had SHA-256 `addd35536511597a02fa0a9ff1e5284677b8883b83e986e43f15a3db996b903e`. The bundled copy omits dice codes and retains [attribution](../Vault/EFF-LICENSE.txt).

## What is stored

- [OfflineStore](../Vault/OfflineStore.swift) writes one opaque UUID file per vault under Application Support. It requests complete file protection and excludes the root and staged files from OS backups. The only shared Keychain record is a device-only, non-synchronizing 32-byte installation salt. File counts, lengths and write times are visible outside encryption.
- Each vault gets independent random master and reserved backup keys. [VaultCrypto](../Vault/VaultCrypto.swift) uses CommonCrypto PBKDF2-HMAC-SHA512 with 600,000 rounds on the versioned pattern bytes and 800,000 on the normalized phrase with a separate random salt. Two authenticated envelopes protect the same key pair. The reserved key has no cloud integration.
- The experimental local format begins with a version byte, a 36-byte slot UUID, a 16-byte recovery salt and two fixed-size 124-byte envelopes. The encrypted snapshot holds the catalog and original bytes. Each seal uses purpose-specific HKDF-SHA256 derivation with a new 32-byte salt and CryptoKit AES-256-GCM. The snapshot authenticates the header and sealed length. A trailing SHA-256 checksum helps report accidental damage when no credential matches. Authentication still requires the secret key.
- The [library](../Vault/SampleLibrary.swift) validates IDs, membership and the relationship between the catalog and files. Twelve original PNGs were rendered from the approved synthetic SVGs at 720 × 720. The app bundle contains those public fixtures in cleartext. Opening, viewing and exporting a saved item use its decrypted bytes.
- One writer prepares a complete encrypted sibling, synchronizes it, reads it back, compares the contents and publishes by same-directory rename under a generation check. A lock invalidates the active handle. A terminated writer can leave an ignored encrypted stage file. A replaced or damaged slot may prevent access to other slots. The store cannot detect every rollback to a prior authenticated snapshot.

## Validation

Xcode 27.3 ran the test targets in separate simulator runs. Twenty unit tests passed, including the source-digest export check, two independent credential fixtures, damaged storage, missing salt, recovery and revocation. Both the iPhone 17e and the 11-inch iPad Pro (M5) on 27.2 passed setup, import, export review, favorites, lock, relaunch, recovery, mismatch and the background interruption tests. The iPad also passed cancellation from inside Files. All twelve original PNGs matched their source files in the simulator bundle and unsigned iOS release archive. Swift warnings were treated as errors.

A separate simulator check saved Poppy field to an empty **On My iPad** destination using the actual Files picker. The saved `Sample-10.png` matched `fixture-10.png` byte for byte at 71,114 bytes, SHA-256 `e9290ca73e3254416eece3635de07d707fe7963d92cd00e401b42b3aba733635`. The repeatable UI suite cancels instead of writing outside the test app. The local save and recovery UI runs were separate checks.

## Scope of the checks

The 16 MiB bound applies to the combined catalog and payload. Each change rewrites the whole snapshot. This is a small offline implementation, distinct from the [proposed streaming format](storage.md). Before admitting personal media, resolve corruption isolation, interrupted-write cleanup, streaming, credential policies, signed-device checks, independent review and a restore rehearsal. The [architecture review](reviews/security-architecture.md) and [export design](reviews/offline-export.md) list the remaining gates. The [backlog](backlog.md) remains the acceptance record.
