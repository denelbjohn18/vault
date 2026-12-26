# Streaming storage and recovery review

Phase 3 evidence is recorded here. See [Phase 4 portable backups](portable-backups.md) for the later Files implementation and restore checks.

**Decision — keep personal media disabled.** This is an internal implementation review of the offline preview. It covers local reads, publication, interruption, migration and the setup clipboard. It does not certify the format, backups, distribution or interoperability with another app. The [original architecture review](security-architecture.md) and [release gates](../storage.md#release-gates) remain relevant.

## Current library format

The table below describes the earlier Phase 3 snapshot. [OfflineStore](../../Vault/OfflineStore.swift) still reads the inline and version 2 snapshots. Version 2 opens without rewriting the slot. A successful write publishes a verified version 3 snapshot with prefix `56 4c 54 03`. The new prefix prevents an older app from ignoring Trash and exposing those items. The header, access routes and existing encrypted originals are unchanged. Older apps cannot open a rewritten slot. Keep a verified pre-upgrade backup for rollback.

Version 3 allows a 16 MiB catalog and a 24 MiB total slot, including up to 20,000 descriptors for at most 10,000 items. Each motion file must belong to one visible or trashed still. Purging marks only authenticated revisions of selected Trash items as pending before publication. Reconciliation removes a marked original only when the published snapshot no longer references it. An interruption before publication keeps the old originals. An interruption after publication leaves cleanup for a later authenticated open. Unmarked objects and sibling vaults are untouched. Filesystem cleanup cannot guarantee physical erasure.

## Original Phase 3 implementation

[OfflineStore](../../Vault/OfflineStore.swift) owns the keys and session. The UI receives a revocable handle, catalog and lengths. [SampleLibrary](../../Vault/SampleLibrary.swift) imports only the twelve bundled PNGs. Gallery cells request their own originals. Export checks the entire selection before presenting Files. It can still hold all selected PNGs in memory. Video playback and large-file export need separate consumers of the range API.

| Record | Contents and checks |
| --- | --- |
| `<vault UUID>` | A single authoritative slot. The Phase 2 header and credential envelopes remain valid. The sealed plaintext starts with `56 4c 54 02` followed by a property list containing the catalog and up to 128 descriptors. Each descriptor contains a revision UUID, byte length and random 32-byte content key. The catalog is capped at 16 MiB and the entire slot at 17 MiB. The external checksum detects damage. Authentication requires the sealed data to open with the expected context. |
| `<vault UUID>.objects/<revision UUID>` | An immutable original. [StreamResource](../../Vault/StreamResource.swift) stores consecutive ciphertexts followed by their respective 16-byte tags. Only creation can seal a resource. Each attempt gets a new key and ID. No encrypted object is updated in place. |
| `<revision UUID>.pending` | A zero-byte intent marker in the object directory, synchronized before the new original is created. A marker alone never makes an item visible. |
| `<random UUID>.stage` | Synchronized candidate slot. Reopening it verifies authentication, byte digest and decoded snapshot equality before the final generation check and rename. |

The original uses [CryptoKit AES.GCM](https://developer.apple.com/documentation/cryptokit/aes/gcm) with 1 MiB chunks and a 256 GiB limit. Its [nonce](https://developer.apple.com/documentation/cryptokit/aes/gcm/nonce) is four zero bytes plus the unsigned 64-bit chunk index starting at zero. Associated data concatenates the fixed UTF-8 purpose `Vault.original.2`, two 36-byte UUID strings (vault, revision), the item ID bit pattern, total length, index and current plaintext length. Integers are 64-bit big-endian. Chunk count follows from total length. Empty resources have zero chunks and an authenticated descriptor. Each read checks exact file size, authenticates every touched chunk and returns at most 1 MiB. A failed cross-boundary request returns no partial bytes.

An import reads a local file handle, encrypts sequential chunks, [synchronizes the file](https://developer.apple.com/documentation/foundation/filehandle/synchronize()), decrypts the stored bytes, compares them to a second pass over the same source handle and verifies the first-pass digest. Source paths never enter the catalog. A provider replacing the path after opening cannot change the pinned handle. Identifying and deleting a Photos asset is outside this contract. Never remove the source based on this check.

## Interruption and migration

[StorageFiles](../../Vault/StorageFiles.swift) requests [complete file protection](https://developer.apple.com/documentation/foundation/fileprotectiontype/complete) and excludes the store from OS backups. Cooperating writers acquire a nonblocking exclusive directory lock. A stale writer must match the current slot digest. An app lock revokes the session before further chunks or publication. The commit point is one same-directory rename under the same guard as session revocation. Cancellation after that point can leave a completed import.

| Interruption | Next open |
| --- | --- |
| During encryption, readback or candidate slot verification | Keep the published slot. Discard a canonical stage under the writer lock. Only after authenticating the catalog, remove marked originals that it does not reference. Retry from the source with new IDs and keys. |
| After rename and before marker retirement | Keep referenced files and clear stale markers. An interrupted cleanup can be repeated. Unmarked objects are left alone. |
| Source changed, device locked or write failed | Do not publish a partial batch. Opening again shows the last committed generation. A failed read of one object does not return a bundled substitute. Other healthy originals remain readable. |
| Missing catalog with an object directory | Preserve the directory. Refuse fresh enrollment. A healthy sibling can still be opened by pattern. Creation and recovery stop on unresolved sibling damage. |
| Phase 2 vault | After authentication, decode the bounded inline payload, write and verify new originals, then switch the slot. A pattern unlock preserves both original envelopes. A reset replaces the pattern envelope. Merely checking the phrase leaves the slot untouched. |

File synchronization and rename were tested across process exits. They do not establish durability during power loss. There is no general transaction across Keychain and the filesystem. If re-enrollment of a missing salt is interrupted, keep the local files and use the recovery words again. Other vaults tied to the missing salt still need their own words.

## Recovery words

**Copy words** appears beside the nine generated words only during setup. It requires a tap. Vault requests a [device-local pasteboard item](https://developer.apple.com/documentation/uikit/uipasteboard/optionskey/localonly) with a [60-second expiry](https://developer.apple.com/documentation/uikit/uipasteboard/optionskey/expirationdate). Regeneration, abandoning setup or locking before completion clears the item only if the pasteboard change count still matches. Completing setup lets the short expiry stand. Vault does not read the general clipboard to compare contents. The change-count check is best effort, since the system does not offer an atomic compare-and-clear here.

Vault still requires ordered re-entry. Re-entering words from the clipboard can succeed even if you have no independent copy. Verify against a separately saved copy. While viewing newly generated words, switching apps preserves the unfinished setup in memory until the earlier of one minute away or the current idle deadline. The clipboard expiry runs from the time of copying. Verification, recovery and all other screens retain immediate background locking. Other apps that receive a paste may retain it indefinitely. There is no recovery-word display in Settings. Words cannot recover deleted files.

## Evidence and remaining work

- Xcode 27.3, one signed physical iPhone on iOS 27.2.1. All 20 Phase 2 baseline tests and 28 updated hosted tests passed. The updated suite took 20.111 seconds. It exercised the device Keychain, the file protection attribute, a 32 MiB input, range reads, recovery and original export bytes. Clipboard tests used isolated named pasteboards. The device’s general clipboard, personal library and Files destinations were outside the tests. A separate iOS 26.5 simulator check copied the exact phrase to an isolated pasteboard. It was present after 30 seconds and absent after 65 seconds. Cross-device behavior still needs a manual check.
- [Storage tests](../../VaultTests/OfflineStoreTests.swift) cover empty and one-byte inputs, both sides of 1 MiB, exact multiples, unaligned reads, malformed lengths, swapped and repeated chunks, substitution, a changed source, missing files, concurrent access, stale credentials, legacy migration, forced lock at three checkpoints and an injected out-of-space error. They do not fill a real device.
- A separate disposable simulator build on iOS 26.5 exited without running teardown during the second chunk, after slot verification and immediately after rename. The next launch retained the old, old and new libraries respectively. Each launch removed the expected uncommitted files and markers. The probe used temporary instrumentation outside the app target. The checked-in tests reproduce these disk states without terminating the test host.
- The same simulator probe wrote, verified and read the end of a 2,049 MiB generated byte stream. A process sample every 200 ms observed up to 158,992 KiB resident, including the app and simulator runtime. This is a sampled simulator observation. It does not measure peak device memory or video decode performance.
- On iOS and iPadOS 27.2 simulators the iPhone 17e and 11-inch iPad Pro passed the four UI tests, including **Copy words**, regeneration, relaunch, pattern recovery, import and Files cancellation.
- The unsigned iOS release archive built with Swift warnings treated as errors. All twelve originals matched the repository byte for byte.

### Release blockers

1. **Data loss.** No restore path exists for loss of the only catalog, app deletion, device loss or an older coherent version replacing the store. Practice restore on a second physical device and document the rollback policy before accepting valuable files.
2. **Device and lifecycle coverage.** Exercise reboots, protected-data transitions, real disk pressure, multi-gigabyte video, peak memory, seek latency and Files destinations on supported hardware, including iPad and the oldest supported OS. Verify backup exclusions and inspect logs and switcher snapshots. UI test recordings may contain disposable test input. Never use personal credentials in automated runs.
3. **Confidentiality.** Directory structure exposes approximate counts, associations, lengths and timing. Swift buffers, decoded previews, the clipboard and exported copies can outlive an unlocked view. Review cleanup and disclosure on hardware before handling personal media.
4. **Independent review.** Validate format fixtures, credential policy, key separation, nonce lifecycle against [NIST SP 800-38D](https://csrc.nist.gov/pubs/sp/800/38/d/final), migration and signed entitlements with an independent reviewer. Resolve findings before distribution.
