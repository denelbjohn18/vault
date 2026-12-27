# Vault build plan

## Version 1 · Offline, free to develop

Build a private iPhone and iPad library that can be used and restored without an account, network access, a backend or paid Apple enrollment. Use Xcode, the simulator and locally signed development builds. No ads, billing, telemetry, CloudKit, device sync or automatic transfers. Complete the native build first. Plan phone-only installation through TestFlight and the App Store [after enrollment](release.md#apple-distribution-later).

Each person gets an independent local library. Keep the list of private vaults hidden. Show contents, settings and storage usage only within the current unlocked vault. Preserve original media by default.

The development build accepts selected photos, videos, paired Live Photos and folder trees. It also offers private camera capture. Use replaceable test copies, a disposable pattern and a fresh set of words. Keep your originals. A large-file test passed on one iPhone. A [two-way restore](reviews/device-restore.md) passed between a physical iPhone and an iPad simulator. Live camera testing, a restore between two physical devices and independent human security review remain open.

| Phase | Status | Completion check |
| --- | --- | --- |
| 1 · SwiftUI foundation | Built | Map the [74 requirements](backlog.md) to the approved screens and build the navigation shell. |
| 2 · Local access | Built | Create a vault, restart, unlock, reset a forgotten pattern using the nine words and export a sample byte for byte. |
| 3 · Streaming storage | Built | Verify chunked originals, isolate imports, survive interrupted writes and invalidate locked sessions. [Evidence](reviews/streaming-storage.md) |
| 4 · Portable backups | Built and exercised with media | Save one encrypted `.vaultbackup` through Files (V072, part of V043). Restore it into a fresh installation with the file, nine words and a new pattern. Refuse wrong words, invalid data and credential collisions. Keep all existing vaults. [Guide and review](reviews/portable-backups.md) |
| 5 · Real media | In progress | [Selected media and streaming backups](reviews/media-imports.md) support original file export and the old backup reader. Validate recording with and without sound, paired Live Photo playback, larger libraries, folder providers and additional previews on physical phones and tablets. Keep source deletion separate and opt-in. |
| 6 · Local privacy and usability | In validation | [Test a backup](reviews/offline-release.md) (V071), limit idle access, obscure folder covers, respond to screen capture and provide offline recovery guidance. Check VoiceOver, large type and sheets on devices. |
| 7 · Release readiness | In progress | Run the [offline release checks](reviews/offline-release.md) for updates, low disk, compatible backups and bundle contents. Verify hardware, independent review, signing and disclosures before distribution. |

### Remaining work for an everyday offline library

The first pilot can use disposable files. Before recommending Vault as a primary library, prioritize these gaps from the [feature backlog](backlog.md).

1. **Safe removal and repair.** [Vault Trash](reviews/offline-release.md#trash-and-original-checks) supports single and batch removal, restoration, confirmed purge and checks for missing or damaged files. Exercise recovery on hardware under disk pressure and after a forced quit. Vault leaves sources in Photos and Files alone (V013, V014, V023, V025).
2. **Capacity and migration.** The local catalog accepts 10,000 items including Trash. One Live Photo uses two resources and one item. A full small-file round trip passed in Simulator. Test a real mixed library, scrolling, memory, concurrent playback and large transfers under low space. Verify an in-place upgrade on a signed device and retain an older compatible backup for rollback (V015, V020, V069).
3. **Media and accessibility.** Verify the supported formats, camera, paired playback, metadata warnings and export with real devices. Provide a clear fallback for unsupported previews. Complete recovery and export with VoiceOver and large type (V022, V029, V035–V037, V068).
4. **Release evidence.** Verify a signed upgrade and two-device restore, close independent review findings, finalize disclosures and test the chosen distribution method. See the [release record](reviews/offline-release.md) and [publisher checklist](legal/release-checklist.md).

### Shortest offline release path

Proceed with recovery and release checks while the camera and second-device tests are pending. For a first iPhone pilot, use disposable inputs. Keep the iPad target and simulator tests. Require physical iPad validation before supporting a tablet release. A second iPhone can be used for the two-device recovery check.

- **Keep before personal use** — a signed upgrade and restore on real devices, interruption and low-storage checks, camera and microphone checks for enabled capture, a manual listening test, accessibility and lock checks, accurate privacy disclosures and an independent review of the candidate.
- **Can follow the first pilot** — salvaging interrupted camera clips, extra viewers, appearance choices, custom icons and localization beyond the initial language. Preserve the recording loss warning and discard incomplete drafts. Destructive duress actions stay out of the offline pilot.
- **Later distribution** — keep the app free. Apple membership and distribution signing can wait until after local development. Family testers should be able to install on their own iPhone or iPad. Connected services remain separate.

### Phase 4 boundary

The app creates an encrypted copy only on request. Choose **On My iPhone**, **On My iPad** or a connected external drive for offline storage. A provider chosen in Files can sync its folder independently. A same-device file will not survive every type of device loss. Keep an off-device copy and the nine words separately.

A test succeeds only after reopening on a fresh installation and checking the catalog and every original. Canceling the picker, losing access, selecting a damaged file or using the wrong words must leave existing vaults intact. Never overwrite a local vault to resolve a conflict. A backup archive and an ordinary unencrypted original export are different actions.

## Version 2 · Connected features

Start only after a separate budget and account decision. Keep all Version 1 functionality available offline.

1. **iCloud backups** (M3, V038–V045). Review the [Version 2 proposal](cloud.md). The maintainer keeps the CloudKit prototype in a separate local archive. Provision an eligible team and container only with approval. Verify private storage, opt-in enrollment, version history, transfer interruption, account changes, quota, retention and restore on replacement hardware. Never treat an old preview preference as consent.
2. **Device sync and nearby transfer** (M4). Validate approval, offline conflict handling, revocation and recovery on separate devices before enabling any automatic transfer.
3. **Family sharing** (M5). Test participant-only encrypted copies with distinct accounts and permissions. Assess links and contribution inboxes separately.
4. **Connected release review** (M7). Recheck signing, privacy disclosures, encryption compliance and update safety for connected features. The offline build can ship separately after its own release checks.

The [original feature checklist](backlog.md) keeps its M0–M8 groupings and requirement IDs for traceability. These are acceptance categories, separate from the numbered delivery phases. [Connected architecture](cloud.md) describes future scope. Optional personalization must preserve the recovery path.

## Stop conditions

Pause expansion if a restore changes an original unexpectedly, an unlocked view leaks between vaults, an edit loses data without consent or an upgrade strands an older archive. Apply the same rule if a future connected feature grants unintended access or turns a local removal into a remote deletion. Keep the last readable format and add a regression test before resuming.

## Planning notes

Each pull request should name its backlog IDs, state the privacy boundary it changes, list tested OS and device combinations and attach only synthetic fixtures. The [feature backlog](backlog.md) is the source of acceptance checks. The [release plan](release.md) governs distribution.

## Recommended improvements

| Priority | Proposed improvement | Proof it works |
| --- | --- | --- |
| 1 | Recovery rehearsal and portable encrypted archive | Restore on another device without modifying the live library. Compare every resource. |
| 2 | Share only a selected set with a named person | Add a new personal photo later. Confirm the relative never sees it. |
| 3 | Preserve originals and review metadata before export | Round-trip Live Photo motion and sound. Verify GPS removal on both parts or block the claim. |
| 4 | Privacy by default | Start offline with no analytics or cloud transfer. Explain device-loss risk and offer backup after setup. |
| 5 | Accessibility and personalization | Complete recovery using VoiceOver. Choose larger type, preferred language and gallery density without revealing preferences before unlock. |
| 6 | Independent assurance | Publish the format and synthetic test vectors. Obtain an independent review and resolve findings before recommending sensitive use. |

These are proposed advantages. Compare with the [reference release notes](https://vaultaire.app/whats-new/) and validate them with actual family users before claiming superiority.
