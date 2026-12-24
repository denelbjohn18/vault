# Phase 1 · iPhone design audit

The approved iPhone handoff shows the core interactions for **4 of 74** [backlog checks](../backlog.md). Another **36** need design details, **23** lack the requested interaction and **11** primarily need engineering or device evidence. These are design findings only. All acceptance checks remain open.

## Priorities

1. **Complete the offline round trip first.** The viewer’s Share action opens link setup ([tour, lines 644–646](../design/vault-ui/tour.html#L644)). Design direct export with cancel and failure states. Cover partial import, lock and restart alongside the existing zero-saved retry. Follow the [build plan](../build-plan.md) with a synthetic photo and compare the exported bytes.
2. **Resolve access rules before using real files.** The [demo review](vault-demo-flow-review.md) describes manual recovery without Keychain. [Storage](../storage.md#key-lifecycle) separately proposes device-only protected phrase redisplay with fresh authentication. The [demo](../design/vault-ui/tour.html#L681) opens saved words directly. Keep manual recovery separate from redisplay, decide the custom-phrase policy and specify confirmation, cooldown and pattern validation.
3. **Preserve the sharing boundary.** [F13–F16](../design/vault-ui/flows.md#f13--create-a-shared-link) show a fixed selection. The [prototype](../design/vault-ui/tour.html#L667) stores one sample link, and the received example uses a separate fixture. Exclude future files from this flow. Design [ongoing whole-vault invitations and additions](../cloud.md) separately.
4. **Before wider testing**, cover restore, device failures, privacy and accessibility on actual devices. S31 explains duress only. Treat the [iPad concept](../design.md) as unapproved and test destructive cases only on disposable setups. M8 remains optional.

## How to read the audit

Compare the [handoff](../design/vault-ui/README.md), [manifest](../design/vault-ui/manifest.json), [flow steps](../design/vault-ui/flows.md), [component notes](../design/vault-ui/reference/components.md) and [prototype](../design/vault-ui/tour.html). Evidence uses [screen browser](../design/vault-ui/index.html) IDs for 31 screens, 50 alternate states (S) and 21 flows (F). The six bottom crops are continuations. Follow in-phone actions, since the outer arrows jump between examples.

**Shown** means the required iPhone interaction is represented. **Partial** means a required control or branch is absent. **Missing** means the central interaction is absent, even where a related screen or placeholder exists. **Runtime** means the deciding evidence is a technical review or executable test without a separate design requirement. References on Missing and Runtime rows give context or an entry point. A dash means no specific screen applies. No native behavior, pixel match or security property was tested here.

| Milestone | Shown | Partial | Missing | Runtime | Total |
| --- | ---: | ---: | ---: | ---: | ---: |
| M0 | 0 | 3 | 0 | 2 | 5 |
| M1 | 2 | 5 | 1 | 2 | 10 |
| M2 | 1 | 13 | 7 | 1 | 22 |
| M3 | 0 | 4 | 2 | 2 | 8 |
| M4 | 0 | 2 | 5 | 0 | 7 |
| M5 | 0 | 3 | 4 | 0 | 7 |
| M6 | 0 | 5 | 1 | 1 | 7 |
| M7 | 0 | 0 | 1 | 3 | 4 |
| M8 | 1 | 1 | 2 | 0 | 4 |
| **Total** | **4** | **36** | **23** | **11** | **74** |

## Requirement matrix

| ID | Requirement | Coverage | Screen, state and flow IDs | Evidence and next action |
| --- | --- | --- | --- | --- |
| V001 | Offline first use | Partial | 01 04 05 13 16 29 · F01 F02 F05 F10 | Local setup through viewing is drawn. Add direct offline export and check the round trip on iOS and iPadOS 17+. |
| V002 | Adaptive library | Partial | 13 14 16 29 · S17 · F02 F21 | Keep the single grid and thumb controls. Specify iPad sidebar, detail, rotation and restoration of selection, focus and scroll. |
| V003 | Free family defaults | Runtime | 04 07 08 25 27 · S04 · F01 F05 | Local choice and source retention are visible. Verify clean-install defaults, no queued telemetry and unrestricted fourth vault, 101st photo and 11th video. |
| V004 | Shared progress | Partial | 09 10 27 · S34 · F06 F18 | Only interruption and outcomes appear. Add live stage, items, bytes, speed, ETA, network, cancel and distinct resumed, canceled and failed states. |
| V005 | Trust boundaries | Runtime | — | Review dependencies, format versions and visibility per actor. Inspect logs, notices, caches and system backups with synthetic secrets. |
| V006 | Pattern rules | Partial | 02 29 · S01 S02 S03 S05 · F01 F02 | The 5×5 grid enables at eight dots. Add strict adjacency and turn feedback, relaxed thresholds and unlock compatibility across mode changes. |
| V007 | Independent vaults | Shown | 29 30 02 13 · S02 S05 · F02 F03 | A miss reveals no list and requires explicit creation and confirmation. Verify a second ordinary vault can hold decoy files without affecting the first. |
| V008 | Protected storage | Runtime | — | Review separate access wrappers, authenticated file and index storage, opaque names and residual size and grouping signals. Inspect on-disk fixtures. |
| V009 | Recovery setup | Partial | 03 · F01 | Generated words, copy, regenerate and self-attestation exist. Add offline guidance, re-entry, loss warning and strength validation if custom phrases remain in scope. |
| V010 | Recovery controls | Partial | 24 03 31 · S06 S07 · F04 F17 | Saved words open directly. Gate reveal, check and rotation. Specify unavailable Keychain and cooldown across relaunch. Test empty vaults and wrong attempts. |
| V011 | Lost pattern | Shown | 29 31 02 13 · S06 S02 · F04 | Type or paste, retry and reset are drawn. The demo normalizes whitespace only. Test case normalization, word order, old-pattern rejection and file access. |
| V012 | Credential changes | Partial | 24 02 · S02 S07 · F17 | Pattern change exists. Add authenticated phrase replacement, pending cloud status and interruption recovery. Keep a verified access route throughout. |
| V013 | Partial damage | Missing | 13 16 26 | Add unavailable badges, locked-device retry, fragment salvage and a preview of losses before repair or removal. Keep intact files accessible. |
| V014 | Storage cleanup | Partial | 26 · F18 | Counts only. Add used and reclaimable bytes, scope confirmation and resumed deletion or compaction status. Verify surviving local and cloud files. |
| V015 | Format upgrade | Runtime | — | Interrupt staged migration, replay edits, retry and verify before switching. Test that older writers cannot damage a newer store. |
| V016 | Photos import | Partial | 06 07 08 10 · S08 S39 · F05 | Selection and review exist. Specify limited access, drag ordering, cloud fetch progress and retry. Check current versions, order and orientation. |
| V017 | Files import | Partial | 06 07 08 · S09 S44 S43 · F08 | The sample picker leads to review. Define the final confirmation, nested folder intake, placeholder downloads and per-item provider failures. |
| V018 | Other sources | Partial | 06 08 · S40 · F08 | Paste leads to review. Add empty and failed paste, drops, extension staging and locked destination assignment. Verify encrypted pending data. |
| V019 | Package preservation | Runtime | 06 · S09 · F08 | The Files picker cannot prove package handling. Round-trip encrypted ZIPs of Pages, Numbers, Keynote and RTFD through Files, drop and extension. |
| V020 | Import resilience | Partial | 08 09 10 · S10 S39 · F05 F06 | Retry assumes zero saved. Add space checks, per-file checkpoints and partial resume. Verify restart and vault switching cannot duplicate or redirect writes. |
| V021 | Quality choice | Shown | 08 · F05 | Optimize storage offers a smaller copy and starts off. Verify original bytes, HDR, video support and skipping recompression when savings are negligible. |
| V022 | Live Photos | Missing | 08 16 | Add paired review, motion and sound playback, still-only loss warning and paired export. Test that the source remains intact. |
| V023 | Source deletion | Missing | 10 · S39 | Originals stay in place. Offer deletion only after verification, with read-only and partial outcomes, Recently Deleted guidance and a reversible prompt preference. |
| V024 | Exact duplicates | Partial | 08 · S11 · F05 | Skip is shown. Add survivor choice and reclaimed space. Test same-vault matching and cross-vault isolation with identical samples. |
| V025 | Organization | Partial | 13 14 19 · S15 S16 S17 S18 S24 S25 S41 S49 · F12 F20 F21 | Create, filter and batch move exist. Add nesting, rename, delete, manual order and persistent sorting. Verify imports default to the open folder. |
| V026 | Covers and previews | Partial | 13 14 · S17 · F21 | The first item supplies the cover. Add local photo or video overrides from both menus, removal and hiding. Test preview repair and device scope. |
| V027 | Notes and search | Partial | 12 13 15 · S13 S14 S19 S20 S38 · F09 F10 | Edit and sample title or tag search exist. Add Markdown and note-body results, save during playback and verify index, history and draft cleanup on lock. |
| V028 | Viewer navigation | Partial | 16 · S21 S46 S47 · F10 F20 | Swipe, filmstrip and favorites exist. Add viewer keyboard controls, zoom, full screen, temporary photo and document rotation, and rename in the viewer and library. |
| V029 | Format previews | Partial | 16 17 · F10 | Only sample media is shown. Add document first pages and unsupported-format export. Verify the still, animated and document matrix. |
| V030 | Video compatibility | Missing | 16 · S22 | Poster only. Design playback preparation, conversion, incompatible codec guidance and original export. Test all six containers and preserve source bytes. |
| V031 | Player controls | Missing | 16 · S22 | Add video and audio transport, scrub, skip, volume and speed. Test early playback, swipe autoplay and loop. |
| V032 | Slideshow | Missing | 13 16 | Define start, stop, rotation and return to selection. Test five-second photos, full videos and lock interruption. |
| V033 | Media editing | Partial | 16 18 · S23 S45 · F11 | Rotate, mirror and reset exist. Add crop, straighten, save-copy versus explicit replace, and video trim to a new clip. Verify original retention. |
| V034 | Offline details | Partial | 17 · F10 | Name, sample type, size or duration and place appear. Add dimensions, dates, camera and coordinates. Verify no map or geocoding traffic. |
| V035 | Private camera | Partial | 11 08 · S12 S42 S43 · F07 | Stills, flip, flash and review are simulated. Specify video, focus, exposure, torch, rotation, retake and iPad layout. Test owned-only capture outside Photos. |
| V036 | Recording privacy | Missing | 11 | Add separate microphone consent, silent video and interrupted-clip recovery. Verify audio continuity for stills, protected temporary storage and cancellation cleanup. |
| V037 | Direct export | Missing | 16 19 20 · F13 | Share opens link setup. Add local viewer export, selection and folder share sheet, verified location removal, unsupported cases and staging cleanup on cancel or success. |
| V038 | Backup policy | Partial | 04 27 · S04 S33 · F01 F18 | Per-vault opt-in exists. Add Back up now and Wi-Fi or cellular controls for both directions. Test scheduling under power, heat and network constraints. |
| V039 | Cloud privacy | Runtime | 27 · S33 · F18 | Inspect private test records for separation of keys, encrypted catalog and recovery data, padded parts and leaks. Document visible sizes, counts and timing. |
| V040 | Incremental versions | Runtime | 27 · F18 | Verify immutable history, reuse on unchanged runs, bounded parallel work, background transfer and edits during upload. |
| V041 | Backup interruption | Partial | 27 · S34 · F18 | Pause and resume exist. Distinguish quota, throttling, damage and user cancellation. Verify cancellation persists until an explicit restart. |
| V042 | Replacement access | Partial | 27 31 · S06 · F04 F18 | Recover with words reopens local access. Separate enrolled-device restore from fresh install and replacement with account and phrase. Test stale entries. |
| V043 | Version restore | Missing | 27 31 | Add snapshot selection, checkpointed download, verification and commit. Compare the complete tree, order, notes, previews and Live Photo pairs. |
| V044 | Backup conflict | Missing | 27 | Require authentication for both copies. Preview merge versus replacement. Verify local survival and rejection of stale uploads. |
| V045 | Backup cleanup | Partial | 27 · S33 · F18 | Backup can be switched off. Separate cache cleanup and cloud deletion. Add fresh, missing, interrupted and rebuild paths that preserve local files. |
| V046 | Sync participation | Partial | 24 27 28 · S50 · F19 | Pairing has an entry. Add per-vault sync status, unlocked peer count and guidance for account mismatch, disabled backup or outdated peers. |
| V047 | Device approval | Partial | 28 · S50 · F19 | Six digits and cancel exist. Add phrase and compatible QR routes, mismatch, timeout and paused competing sync. Test both peers. |
| V048 | Compatibility | Missing | 28 31 20 | Show incompatible-session guidance, older-device phrase fallback and bearer-link limitations. Require independent review before protection claims. |
| V049 | Incoming changes | Missing | 13 16 | Add thumbnail-first pending states, tap to prioritize and retry. Check locked sender delivery and skipping completed parts. |
| V050 | Offline merge | Missing | 13 28 | Preview mass removal and require confirmation. Replay edits twice in both orders and verify additions, duplicates, deletions and folder order converge. |
| V051 | Disconnect | Missing | 24 28 | Add disconnect with retention summary and explicit reconnect. Check peer access, pending changes and account isolation. |
| V052 | Nearby move | Missing | 28 | Separate local Wi-Fi migration from sync. Add destination scan, permission denial, interruption and source removal only after verified destination unlock. |
| V053 | Named family access | Missing | 20 21 23 · F13 F16 | A link label supplies no recipient approval. Require recovery, device approval, signed per-recipient copies and explicit consent to future whole-vault updates. Test forwarding and vault isolation. |
| V054 | Bearer link | Partial | 20 21 22 23 · S27 S30 · F13 F16 | Creation and opening are independent samples. Add copy, forwarding and public-record warnings, and signature failure. Test iOS 26+ across accounts and inspect requests and logs for secrets. |
| V055 | Link policies | Partial | 20 21 22 · S26 S36 S37 S48 · F13 F14 | View-only, expiry, export and screenshot warning exist. Add open limits, capture policy and retained-copy disclosure. Test persistence and blocked paths. |
| V056 | Add-only access | Missing | 23 · S30 | Received files are read-only. Define contribution controls and 100 MiB and 64-item limits. Block edits, deletes, camera, source deletion and orphan recovery. |
| V057 | Shared additions | Missing | 22 23 | Add audience warning before submission, an additions folder with previews deferred until open and a return to view-only without revoking. |
| V058 | Publishing updates | Missing | 21 22 | The preview excludes future files. For ongoing shares, add queued, retry and low-space states. Check order and that unshared vaults stay idle. |
| V059 | Revocation | Partial | 22 · S27 S28 S29 · F15 | Confirmation jumps to revoked. Show pending offline and retry, recipient denial on refresh and active-list cleanup. Verify independent links survive. |
| V060 | Locking | Partial | 13 24 25 29 · S32 · F02 F17 | Manual, immediate and one-minute choices exist. Add background, two- and five-minute and face-down rules. Test switcher shielding, key and preview cleanup and sleep reset. |
| V061 | Visibility | Partial | 25 29 14 · S32 · F17 | Trail and filenames have switches. Add covers and explicit external-display approval for owned items only. Verify locked preferences, reset and blank received content. |
| V062 | Duress setup | Partial | 25 · S31 · F17 | Explanation only. Keep decoys ordinary. Design one explicit designation, irreversible-loss warning, readiness check, safe simulation and cancel with no effects. |
| V063 | Armed response | Runtime | 29 13 · F02 | Use the ordinary unlock appearance. On disposable hardware verify interrupted cleanup, job cancellation, surviving vault, reset, phrase rotation and queued revocations. |
| V064 | Duress isolation | Partial | 25 31 · S31 · F17 | Local removal is described. Add permanent-loss and erasure limits and explicit phrase restore. Verify no deletion propagation, automatic refill or backup pruning. |
| V065 | Appearance | Missing | 24 | Only the approved shield is supplied. Specify themes, seven discreet icon choices, reset and an eligible Shortcuts tile with label limit. Test lock on every launch path. |
| V066 | Accessibility and locales | Partial | 02 13 15 31 · F01 F04 F10 | Component notes cover motion and larger text. Map locales and add RTL, long errors, plurals and scalable layouts. Test VoiceOver, keyboard access and reduced motion. |
| V067 | Support | Missing | 01 24 29 | Provide offline guidance, update notes with reopen and a protected feedback draft with optional address and explicit send. |
| V068 | Device matrix | Runtime | 13 16 19 · F10 F12 | Exercise oldest and current OS builds across phone and tablet, changing windows, keyboards, external displays and applicable hinge layouts. Check selection retention. |
| V069 | Load and integrity | Runtime | 08 13 16 27 | Measure unlock, memory, disk and scrolling with 10,000 items and multi-GB playback during import and backup. Verify integrity after each interruption. |
| V070 | Family release | Runtime | F04 F05 F15 F18 | Record signed builds, install and upgrade, offline export, independent restore, revoked access and duress isolation. Review risks, key handling, permissions and disclosures. |
| V071 | Restore rehearsal | Missing | 27 | Add an isolated test restore, sample verification, result and discard. Verify no change to live data or backup history. |
| V072 | Portable archive | Partial | 27 · S35 · F18 | Export is explanatory. Add versioned archive save to Files, offline open, verification and restore to a second device. Compare tree, metadata and bytes. |
| V073 | Selected collection | Shown | 19 20 21 · S24 S26 · F13 | Owner previews the selected set and permissions with future additions excluded. Compare the actual recipient view and test that later private items never appear. |
| V074 | Export review | Missing | 17 20 21 · S26 | Location applies to links. Add direct export preview of retained location, device and filename data. Verify redactions and unchanged originals. |
