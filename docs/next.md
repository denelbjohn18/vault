# First sprint and product priorities

## Start with the recovery test

Build a single offline loop before implementing sync. Use a generated photo and a disposable vault. Target Xcode 27 with iOS 17 deployment, a SwiftUI application, a local Swift package and unit and UI test targets.

1. **PR 1 — Shell.** Add the project, a neutral launch screen, original grid, empty gallery, explicit Lock and a privacy cover for all scenes. Use an in-memory fake catalog. Test phone, tablet, background and foreground.
2. **PR 2 — Storage.** Review the [key and storage design](storage.md). Write fixtures, credential and transaction tests before connecting Keychain or persisting content. Check that an interruption leaves a complete generation.
3. **PR 3 — Round trip.** Import one original through PhotosPicker. Verify the encrypted commit, lock, quit, relaunch and recover with the phrase. Export and compare bytes. Repeat with a wrong pattern, missing file and low storage.
4. **PR 4 — Device proof.** Exercise a Live Photo and a large video. Measure peak memory, unlock time and seeking. Verify signing and CloudKit entitlements using a disposable record before estimating sync.

Exit when the offline original survives recovery and no prior vault image appears after locking or switching. Record the build, device class, OS and synthetic results. No real family data during this stage.

## Improvements ranked by user impact

| Priority | Proposed improvement | Proof it works |
| --- | --- | --- |
| 1 | Recovery rehearsal and portable encrypted archive | Restore on another device without modifying the live library. Compare every resource. |
| 2 | Share only a selected set with a named person | Add a new personal photo later. Confirm the relative never sees it. |
| 3 | Preserve originals and review metadata before export | Round-trip Live Photo motion and sound. Verify GPS removal on both parts or block the claim. |
| 4 | Privacy by default | Start offline with no analytics or cloud transfer. Explain device-loss risk and offer backup after setup. |
| 5 | Accessibility and personalization | Complete recovery using VoiceOver. Choose larger type, preferred language and gallery density without revealing preferences before unlock. |
| 6 | Independent assurance | Publish the format and synthetic test vectors. Obtain an independent review and resolve findings before recommending sensitive use. |

These are proposed advantages. Compare with the [reference evidence](evidence.md) and validate them with actual family users before claiming superiority.
