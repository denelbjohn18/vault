# Vault feature backlog

**Delivery order** · The [roadmap](build-plan.md) keeps Version 1 offline. Phase 4 previews V072 and the local verification step of V043 with [portable Files backups](reviews/portable-backups.md). The [Phase 5 preview](reviews/media-imports.md) includes work on selected imports, nested folders, paired Live Photos, camera capture, export and streaming backups from V016, V017, V022, V035–V037 and V072. The [iPhone and simulated iPad round trip](reviews/device-restore.md) passed. A second physical device is still required for V072. The [in-app backup test and idle lock](reviews/offline-release.md) cover V071 and part of V060. Full M3 cloud backup, M4 device sync and M5 sharing move to Version 2. Checkboxes track the complete acceptance criteria.

Vault is an independent iPhone and iPad app for personal and family use. Each unchecked item is a proposed acceptance test. Mark it complete only with a passing test or a repeatable device check. Use synthetic files and disposable accounts for destructive tests.

The reference is public Vaultaire behavior through [2.7.15, December 20, 2026](https://vaultaire.app/whats-new/). Current feature guides take precedence over older descriptions. Sharing uses links, for example. Recovery uses phrases. The scope excludes reading another app’s vaults or reusing its assets, wording, services or file formats.

**Family defaults** — All features are free. Telemetry, cloud backup, sync and duress start off. Imports preserve originals by default and leave source files in place. M0–M7 cover the target experience and release checks. M8 lists improvements to bring forward where practical.

## M0 · Foundations

Compare the [App Store listing](https://apps.apple.com/us/app/photo-vault-vaultaire/id6758529311), [privacy policy](https://vaultaire.app/privacy/) and [feature overview](https://vaultaire.app/features/).

- [ ] **V001** Start offline on iOS and iPadOS 17 or later. Create, unlock, import, view and export without signing up, enabling iCloud or granting unrelated permissions.
- [ ] **V002** Build an original interface with a single unlock surface, a one-handed phone library and a resizable iPad sidebar and detail view. Resize or rotate mid-preview and retain the item, focus and scroll position.
- [ ] **V003** Verify the family defaults on a fresh install. Exceed three vaults, 100 photos and ten videos without a paywall. Check that analytics, ad attribution and crash uploads never start or queue.
- [ ] **V004** Give long jobs a common progress view with stage, item counts, bytes, speed, estimated time, network state and cancellation where applicable. Interrupt a job, reopen and distinguish paused, canceled and failed work.
- [ ] **V005** Use reviewed libraries and versioned storage. Document what a locked phone, unlocked app, cloud provider and link holder can see. Inspect logs, notifications, caches and system backups for sample secrets.

## M1 · Local vaults and recovery

See [patterns](https://vaultaire.app/features/pattern-encryption/), [recovery phrases](https://vaultaire.app/features/secret-phrase/), [privacy](https://vaultaire.app/privacy/) and [storage and repair updates](https://vaultaire.app/whats-new/).

- [ ] **V006** Draw and confirm a pattern on a 5×5 grid. Strict mode defaults to adjacent moves, eight or more dots and two turns. Relaxed mode allows jumps with six dots and one turn minimum. Changing modes preserves existing unlocks.
- [ ] **V007** Open independent vaults by pattern with no picker, count or recent list. A decoy supports real files. An unfamiliar pattern shows an empty state without overwriting data or silently creating a vault.
- [ ] **V008** Protect each vault with a random master key wrapped separately for pattern and recovery access. Verify AES-256-GCM protection for files, indexes, names, metadata and thumbnails. Disk names use random identifiers and no vault labels. Document residual grouping and size signals.
- [ ] **V009** Generate a nine-word recovery phrase or accept a strength-checked custom phrase of six or more words. Guide offline storage, confirm the words and explain the consequence of losing both credentials.
- [ ] **V010** Protect local recovery records separately in device-only Keychain storage. Require authentication to reveal, check or regenerate a phrase. Test an empty vault, a wrong phrase, repeated failures and a relaunch during cooldown.
- [ ] **V011** Recover from the lock screen by entering or selecting words. Accept case and whitespace variations, reject reordered words and set a new pattern. Verify the old pattern fails and every file still opens.
- [ ] **V012** Change a pattern offline. Reconcile access records when iCloud returns. During phrase rotation, show any pending cloud update and keep a working recovery path across interruptions.
- [ ] **V013** Open intact items when others are missing. Mark unavailable files and offer to save verified fragments or remove them. Distinguish a locked device from corruption. Preview losses before repair or deleting stranded data.
- [ ] **V014** Display vault size and reclaimable space. Compact sparse storage after bulk deletion and verify surviving files. Resume interrupted file or vault deletion without touching other vaults or cloud copies.
- [ ] **V015** Migrate beside the old store after unlock. Verify contents and intervening edits before switching. Interrupt midway, retry and prevent older builds from writing over a newer format.

## M2 · Import, library, camera and export

Use the [release history](https://vaultaire.app/whats-new/), [camera guide](https://vaultaire.app/features/secure-camera/), [format and folder FAQ](https://vaultaire.app/) and [App Store version history](https://apps.apple.com/us/app/photo-vault-vaultaire/id6758529311).

- [ ] **V016** Import from Photos with limited access, drag selection and ordered batches. Fetch current versions of cloud-only assets with progress and retry. Preserve orientation and selection order.
- [ ] **V017** Import arbitrary files or an entire nested folder from Files immediately on confirmation. Download iCloud Drive placeholders, preserve hierarchy and report inaccessible provider items individually.
- [ ] **V018** Support drag and drop, explicit Paste and the Share Extension. Test empty clipboard feedback and a large video when copying fails. Keep pending imports encrypted while locked. Require a destination ticket or explicit assignment after unlock.
- [ ] **V019** Archive Pages, Numbers, Keynote and RTFD packages as encrypted ZIP items through Files, drag and drop and the share sheet. Verify the exported archive retains every package component.
- [ ] **V020** Check free space before import. Stream large items, report per-file progress and retry stalled stages. Switch vaults, force quit and resume without duplicates, lost items or cross-vault writes.
- [ ] **V021** Default to original bytes. Offer smaller photo and video copies, preserve HDR where supported and skip wasteful recompression. Compare an original export byte for byte and verify optimized copies shrink.
- [ ] **V022** Keep Live Photo stills, motion and sound together by default. Play and export a genuine pair to Photos. A still-only option explains what will be lost and protects the source pair.
- [ ] **V023** Offer optional source deletion only after verifying saved copies. Test Photos and Files permissions, read-only sources, partial failures, the Recently Deleted explanation and disabling or restoring the prompt.
- [ ] **V024** Find exact duplicates using encrypted fingerprints scoped to one vault. Select the survivor, report recovered space and optionally skip duplicates on import. Identical files in another vault remain undisclosed.
- [ ] **V025** Create, nest, rename, move and delete folders and items in single and batch actions. Add files inside empty folders. Verify manual ordering per folder and persistent sorting and type filters per vault.
- [ ] **V026** Generate and repair thumbnails as needed. Show automatic folder covers, choose a local photo or video cover from either context menu, remove it or hide all covers. Confirm overrides stay on this device.
- [ ] **V027** Create and edit encrypted text and Markdown notes. Save during media playback. Search filenames and note contents while unlocked, then lock and verify no readable index or search history remains.
- [ ] **V028** Swipe or use keyboard arrows across photos and videos. Zoom and toggle full screen. Rotate photo and document previews in 90° steps for this session only. Rename from the viewer or library.
- [ ] **V029** Display JPEG, HEIC, TIFF, RAW, WebP and animated GIF/WebP. Generate first-page previews for PDF, Office, iWork and text where supported. Offer export for unknown formats.
- [ ] **V030** Play MOV, MP4 and M4V. Convert supported MKV, WebM and AVI tracks locally for playback while retaining the original. Report incompatible codecs promptly with recovery or export options.
- [ ] **V031** Start video before full decryption, autoplay on swipe and loop. Test live scrubbing, ten-second skips, volume and 0.5×–2× speed with video and MP3, M4A and WAV audio.
- [ ] **V032** Play a mixed slideshow with five seconds per photo and full video duration. Rotate during playback, stop on lock and keep the selected item on exit.
- [ ] **V033** Crop, rotate, flip and straighten a photo in memory. Save a copy or explicitly replace it. Trim a video into a separate encrypted clip and verify the source remains unchanged.
- [ ] **V034** Inspect format, dimensions, size, dates, camera and coordinates offline. Verify that opening file details makes no map or geocoding request.
- [ ] **V035** Capture stills and video only in an unlocked owned vault, full screen on iPad. Test front and rear lenses, focus and exposure by touch, flash, torch, rotation, preview, retake and save without writing to Photos.
- [ ] **V036** Ask separately for microphone access. Denial permits visibly silent video. Stills leave music playing. Keep stills in memory, protect temporary movies from device backups, clean up on cancellation and recover interrupted clips into encrypted pending imports when possible.
- [ ] **V037** Export directly from each viewer or send selections and entire folder trees through the share sheet. Offer lossless location removal for supported formats. Check exported metadata, flag unsupported cases and clear staging after success or cancellation.

## M3 · Encrypted backups

See the [backup guide](https://vaultaire.app/features/encrypted-icloud-backup/), [device enrollment rules](https://vaultaire.app/privacy/) and [backup fixes](https://vaultaire.app/whats-new/).

- [ ] **V038** Opt in per vault. Run manually, schedule about a minute after changes and aim for a daily check when iOS allows. Default to Wi-Fi and offer cellular backup and restore. Test low power, heat and network changes.
- [ ] **V039** Use separate backup keys and encrypt the catalog, recovery records and padded data parts locally before private CloudKit upload. Inspect test records for readable names, files or credentials and disclose visible sizes, counts and timing.
- [ ] **V040** Preserve version history and reuse unchanged parts. Run parallel checks and transfers with bounded memory. Upload in the background when permitted. Verify edits during an upload reach the next version and unchanged runs avoid duplicates.
- [ ] **V041** Resume interrupted transfers with backoff for throttling or quota errors. Stop on damaged data with an actionable explanation. Cancel a running backup and confirm timers, relaunch and sync cannot restart it until requested.
- [ ] **V042** Permit pattern restore only with the originating device’s enrollment key. Test a clean reinstall and a second device using the phrase and matching iCloud records. Stale Keychain entries must not block recovery.
- [ ] **V043** Restore and verify a prior version before committing it. Check files, custom order, nested folders, notes, thumbnails and Live Photo pairs. Resume interrupted downloads without fetching verified parts again.
- [ ] **V044** On a same-pattern conflict, authenticate both copies and offer a previewed merge or explicit replacement of the old backup. Verify local files survive both routes and stale uploads cannot overwrite a newer backup.
- [ ] **V045** Distinguish disabling backups, freeing local caches offline and deleting cloud versions. Resume cleanup after restart. Handle a fresh account, missing backup area, interrupted migration and guided rebuild without deleting local vaults.

## M4 · Device sync and nearby transfer

See [device setup and merge behavior](https://vaultaire.app/features/device-sync/) and the [2.0 and 2.7 updates](https://vaultaire.app/whats-new/).

- [ ] **V046** Enable sync per vault over private encrypted backups on the same iCloud account. Show participating device counts only after unlock. Explain wrong accounts, disabled backup and outdated peers without blocking local access.
- [ ] **V047** Add a device by phrase or, on iOS 26+ peers, scan its QR code and confirm matching six-digit numbers. Test mismatch, timeout and cancellation. Pause competing sync during approval.
- [ ] **V048** Test reviewed hybrid protection for pairing, transfer and recipient-bound share keys. Document the bearer-link limitation and gate any claim of hybrid link parity on an independently verified suite. Reject incompatible sessions with clear guidance and retain phrase restore on older systems.
- [ ] **V049** Deliver prepared changes while the sender is locked when iOS permits. On receiver unlock, show incoming thumbnails first. Tap a pending item to prioritize it. Verify retries skip completed parts.
- [ ] **V050** Replay concurrent offline changes in both orders and twice. Preserve unseen additions, collapse identical imports, honor observed deletions and converge on the same folders and ordering. Require confirmation before mass removal.
- [ ] **V051** Disconnect this device while retaining local content, cloud history and peer access. Reconnect explicitly, reconcile pending changes and confirm an iCloud account switch cannot mix vaults.
- [ ] **V052** Move one open vault over local Wi-Fi by scanning the destination code without iCloud. Test denied network permission and disconnection. Offer optional source removal only after verification and a successful destination unlock.

## M5 · Sharing with other people

Follow the current [sharing guide](https://vaultaire.app/features/secure-sharing/), [privacy disclosures](https://vaultaire.app/privacy/) and [two-way sharing changes](https://vaultaire.app/whats-new/). Older phrase-based invitations are historical.

- [ ] **V053** Test a named read-only family invitation with public participation disabled and an independently approved recipient key. Forward the invitation and verify an unapproved device cannot open it. From an owned vault with recovery configured, create a separate signed encrypted copy for each recipient. Explain that the whole vault and future updates are included. Verify a second personal vault stays private.
- [ ] **V054** Create, copy and open a bearer link across different iCloud accounts on iOS 26+. Keep its secret out of web requests and logs. Validate the owner signature before display. Explain link forwarding and public CloudKit record linkability.
- [ ] **V055** Default to view-only. Set expiration, successful-open count, export and capture policies per link. Verify limits across relaunch, suppress blocked export paths and lock on detected capture. Explain that recipients can retain copies.
- [ ] **V056** Allow additions without edits or deletions of existing content. Enforce 100 MiB per incoming item and 64 waiting items. Disable direct camera capture, source deletion and orphan recovery inside received vaults.
- [ ] **V057** Route contributions into a dedicated additions folder. Defer previews until the owner opens each item. Explain before submission that imported additions reach all recipients. Switch back to view-only without revoking access.
- [ ] **V058** Publish encrypted changes automatically, queue edits during upload and retry incomplete updates. Preserve folder structure and order. Pause before filling recipient storage and avoid work for unshared vaults.
- [ ] **V059** Revoke one link offline, show pending status and retry online. Confirm access ends on the recipient’s next successful check. Remove exhausted or deleted shares from the active list and preserve other links.

## M6 · Privacy, duress, appearance and languages

Compare [duress behavior](https://vaultaire.app/features/duress-mode/), [alternate icons](https://vaultaire.app/features/app-icons/), [localization history](https://vaultaire.app/whats-new/) and [platform controls](https://apps.apple.com/us/app/photo-vault-vaultaire/id6758529311).

- [ ] **V060** Lock manually, on backgrounding, after 1, 2 or 5 idle minutes or optionally face down. Obscure app switcher snapshots, clear active keys and previews and test that a long foreground task does not leave a permanent sleep override.
- [ ] **V061** Toggle pattern trail, filenames and covers independently. Hide sensitive settings while locked. Keep external displays blank until explicit approval for owned media, always blank for received vaults. Reset approval on disconnect or lock.
- [ ] **V062** Keep ordinary decoys non-destructive. Require explicit setup for one duress vault with irreversible-loss warnings, a recovery readiness check and a safe simulation. Verify canceling setup changes nothing.
- [ ] **V063** On a disposable device, trigger the armed pattern. Open the designated vault without a wipe notice, stop competing jobs and remove other local keys, recovery mappings, indexes, files, temporary copies and pending imports. Repeat after interruption. Confirm the trigger resets, the surviving phrase rotates and revocation of its outgoing shares is queued.
- [ ] **V064** Verify duress never publishes deletions or automatically repopulates removed vaults. Preserve peer data and isolate backups even from bulk cleanup. Restore each explicitly by phrase. Document unrecoverable local-only loss and limits of flash erasure.
- [ ] **V065** Support system, light and dark appearance. Preview, apply and reset seven original related, discreet icons. On iOS 18+, offer a Shortcuts tile with a custom label up to 20 characters. Every launch path respects locking.
- [ ] **V066** Map the 31 App Store languages to the 34 reported localizations, verify regional variants and test each supported locale. Check right-to-left layouts, long errors, plural forms, Dynamic Type, VoiceOver, keyboard navigation and reduced motion.

## M7 · Family release checks

Use the [App Store version history](https://apps.apple.com/us/app/photo-vault-vaultaire/id6758529311), [release notes](https://vaultaire.app/whats-new/) and [feedback policy](https://vaultaire.app/privacy/) for regression cases.

- [ ] **V067** Include an offline guide to setup, decoys, recovery, backups, device moves and sharing. Show release notes once per update with a way to reopen them. Keep feedback drafts encrypted, reply address optional and submission explicit.
- [ ] **V068** Run phone and tablet checks on the oldest supported OS and a current release. Exercise small, wide, split and changing window sizes, external displays, hardware keyboards and hinge-safe layouts where supported. Preserve selection through layout changes.
- [ ] **V069** Test a 10,000-item library and a multi-gigabyte video during parallel backup, import and playback. Record unlock time, memory, disk use and scrolling. Verify file integrity after low storage, force quit, screen lock and network loss.
- [ ] **V070** Before family distribution, rehearse clean install, upgrade, offline export, independent restore, revoked sharing and duress isolation. Record test builds and unresolved risks. Review key handling, permissions and privacy disclosures before recommending real data.

## M8 · Recommended improvements

These are original proposals informed by the [recovery guide](https://vaultaire.app/features/secret-phrase/), [backup guide](https://vaultaire.app/features/encrypted-icloud-backup/) and [sharing limitations](https://vaultaire.app/features/secure-sharing/).

- [x] **V071** Offer a restore rehearsal in isolated temporary storage. Verify a sampled file and discard the rehearsal without changing the live vault or its backup history. [Evidence](reviews/offline-release.md)
- [ ] **V072** Before storing irreplaceable media, export a versioned encrypted archive to Files for people without iCloud. Restore it offline onto a second device and compare the full folder tree, metadata and file bytes.
- [ ] **V073** Offer a hand-picked collection for sharing. Preview the exact recipient view and prove later additions outside the collection never propagate.
- [ ] **V074** Add an export privacy preview that lists retained location, device and filename metadata. Confirm the selected redactions against the output and leave the vault original untouched.
