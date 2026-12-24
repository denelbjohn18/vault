# Phase 1 · Native foundation

This is the historical [Phase 1 baseline](https://github.com/denelbjohn18/vault/tree/0456c7815b066b9f83263b45751dc5e63bd25b53). See the [offline storage milestone](offline-vault.md) for the current app and recovery behavior.

The [Xcode project](../Vault.xcodeproj) runs offline without an account, a developer team or a cloud container on the simulator. Use the shared **Vault** scheme in Xcode 27 with Swift 6. The minimum deployment target is iOS and iPadOS 17. This build uses the approved iPhone layout with a capped content width on iPad. A tablet sidebar and detail layout still need design approval.

**Use disposable patterns and bundled samples only.** The app keeps practice words, patterns, preferences and library state in process memory. Locking dismisses private views. It does not encrypt or erase the underlying data. Quitting clears the session. Copying the nine practice words explicitly writes them to the local pasteboard with a two-minute expiry. The app has no Photos, camera, cloud, sharing or analytics integration.

## Try the build

| Path | What to check |
| --- | --- |
| Create · 01–05 | Tap or draw through eight different dots, then repeat. Retrace one step to undo it. Mismatch clears the second attempt. Generate new practice words, keep them for this session and choose a sample backup preference. |
| Import · 06–10 | Choose Photo library, review the synthetic selection and preview an interruption. Retry, then view the files. Files and Paste use samples too. Duplicates are skipped. Storage optimization, camera and notes are unavailable. |
| Browse · 13–16, 19 | Open a photo, swipe, mark a favorite, return and filter. Search by sample title or tag. Create a folder in Folders, then use Select and Move to folder in Files. A video sample is a static image. |
| Lock · 24–25, 29–30 | Lock manually or background the app. A matching pattern opens Files. An unknown pattern offers a separate empty vault without listing the others. Hide filenames applies to one vault. Hide pattern trail applies to the shared entry pad. |
| Recover · 31 | From Unlock, choose Recover and enter the nine practice words in order. Set and confirm a new pattern. Check that the old pattern misses and the new one opens the same files. No saved-word redisplay is available. |
| Preview · 04, 27 | Toggle the sample backup preference for one vault. No data leaves the app. Sync, invitations, editing, direct export, real backup, archive restore and duress actions remain future work. |

## Where to work

- [Design.swift](../Vault/Design.swift) contains type roles, colors, layout and controls. The [asset catalog](../Vault/Assets.xcassets) uses the approved shield, squirrel artwork, Phosphor symbols and twelve synthetic illustrations. Native TrueType files were decompressed from the handoff’s WOFF2 files. The bundled licenses accompany the assets.
- [VaultApp.swift](../Vault/VaultApp.swift) routes between setup, recovery, unlock and a single library. It covers the app window while inactive and locks on background. [DemoSession.swift](https://github.com/denelbjohn18/vault/blob/0456c7815b066b9f83263b45751dc5e63bd25b53/Vault/DemoSession.swift) owns the disposable records. Replace that boundary before allowing personal content.
- [PatternView.swift](../Vault/PatternView.swift), [SetupViews.swift](../Vault/SetupViews.swift), [LibraryRoot.swift](../Vault/LibraryRoot.swift), [LibraryView.swift](../Vault/LibraryView.swift), [SampleImportView.swift](../Vault/SampleImportView.swift) and [SettingsView.swift](../Vault/SettingsView.swift) implement the native screens. The HTML tour is a reference only.
- [Unit tests](../VaultTests) cover pattern rules, recovery, isolation, cleanup and asset loading. [UI tests](../VaultUITests) follow setup, sample import, favorites, locking, relaunch, mismatch and background interruption. Open the Xcode test report to see the retained simulator screenshots. The [GitHub workflow](../.github/workflows/ios.yml) runs the shared scheme on an available iPhone simulator after publication.

## Local verification

Xcode 27.3 ran seven unit tests and two interface tests on each simulator. The screens reviewed on both were Welcome, Create pattern, Files and Settings. The iPhone check also covered the storage choice and import review. These spot checks do not establish pixel parity across the entire design.

| Destination | Outcome |
| --- | --- |
| iPhone 17e · iOS 27.2 Simulator | 9 passed, 0 failed, 0 skipped |
| iPad Pro 11-inch (M5) · iPadOS 27.2 Simulator | 9 passed, 0 failed, 0 skipped |
| Generic iOS device · Release | Unsigned archive succeeded with Swift warnings treated as errors |

The GitHub workflow and simulator selection were checked locally. No hosted run, signed installation or physical-device verification has been performed.

## Remaining gates

The [audit](reviews/phase-1-design-audit.md) scores the design. Keep [acceptance checks](backlog.md) open until their device or review evidence exists. The unsigned archive only checks that a release build compiles and packages for iOS.

1. Finish the [M0 checks](build-plan.md) for threat review, signing, CloudKit capabilities and two physical devices. Check the oldest supported OS, VoiceOver, large text and the app switcher on real hardware.
2. Settle V006, V009 and V010 before implementing access. The eight-dot interaction and small practice vocabulary are UI fixtures. Decide how phrase confirmation and authenticated redisplay should work with manual recovery.
3. Design direct export (V037) and partial or canceled import (V004 and V020). Build the first reviewed offline storage path with a synthetic image. Lock, restart, recover and compare exported bytes with the original. Interrupt a write and verify that the previous complete version survives.
