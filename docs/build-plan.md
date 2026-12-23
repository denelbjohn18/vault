# Build sequence and release decisions

Build one native iPhone and iPad app called Vault, a working name. The first useful release lets one person import a photo, lock it, recover it and export the exact original while offline. A family member who installs the app gets a separate private library. Access to anything else requires an explicit invitation.

## Product decisions

- The family edition is free and unlimited within device and iCloud capacity. Keep billing, advertising and telemetry out of that target.
- Keep local access independent of an Apple Account. Opt in per vault to encrypted iCloud backup. Explain explicitly that loss of a local-only device may mean permanent loss. Preserve originals by default and offer storage optimization with an expected trade-off before import.
- Use a new interface, original artwork and a new encrypted format. No compatibility with another product's private containers. Include a migration assistant for ordinary exported files and a portable archive for leaving Vault.
- Never show a list of all private vaults. Show invitations, sync peers, usage and recovery status only in the relevant unlocked context. Sharing an album, sharing an installation and adding one's own device are separate actions.
- Require an independently reviewed crypto design and restore rehearsal before trusting the app with irreplaceable media. No dates, screenshots or security claims in this plan represent shipped functionality.

## Work plan for one experienced iOS engineer

These are estimates of focused engineering time, with implementation assistance and test devices available. They exclude external review queues, translations and App Review. Work sequentially at first. Camera and gallery work can proceed in parallel with cloud work once the storage API stabilizes.

| Phase | Effort | Deliverable and gate |
| --- | --- | --- |
| M0 / Foundations | 1 week | Review the threat model, signing and CloudKit capability spike. Sketch access, recovery and import. Archive a minimal build on two devices. |
| M1 / Local vault | 2-3 weeks | Implement keys, format, atomic commits, recovery and lock. Recover an original after losing the normal access pattern. No network dependency. |
| M2 / Media | 3-5 weeks | Import, camera, viewer, folders, editing, extension and export. Run a personal alpha with synthetic media after full round trips. |
| M3 / Backups | 2-3 weeks | Restore a validated snapshot to a fresh device. Interrupt every upload stage. Verify an older good snapshot survives. Prototype portable export here. |
| M4 / Devices | 2-3 weeks | Exercise offline merges, device approval and direct Wi-Fi migration. Require identical intended state across two peers after reordered delivery. |
| M5 / Sharing | 2-4 weeks | Add named family shares first, then link mode. Use two Apple Accounts. Prove that a contributor cannot mutate the published originals. |
| M6 / Privacy and polish | 2-3 weeks | Test discreet access, deliberate local removal, alternate appearances, accessibility, languages, iPad and protection across windows. |
| M7 / Release | 2-3 weeks | Test the signed distribution build, recovery after an upgrade, privacy declarations and recovery instructions. Resolve data-loss and security findings. |
| M8 / Personalization | Optional | Prioritize extra capabilities by demonstrated need. Protect the core recovery path from optional services. |

The personal alpha is approximately 6-9 engineering weeks. Full family scope through M7 is approximately 16-25 weeks. Re-estimate after M1 and the media compatibility tests. A codec or CloudKit constraint can move this range substantially.

## The first ten working days

1. Day 1. Create the app and test targets in Xcode, choose unique identifiers, pin the toolchain, enable strict concurrency and verify a physical install. Capture a minimum-device and current-device build in CI.
2. Day 2. Model trust boundaries, public metadata and the unlocked interval. Write the recovery, migration and duress invariants as failing tests. Set up generated photos, files and one large video.
3. Day 3. Prototype the new grid, accessible tap sequence, blank result and recovery screen. Validate a 5 by 5 target layout on a small iPhone and split-screen iPad.
4. Day 4. Prove required entitlements with a disposable private CloudKit record. Verify app-group staging and Keychain access after lock. Keep the extension out of the main key group.
5. Day 5. Review the format and dependency choices. Benchmark the two local derivations and Argon2id on physical devices. Prove seeking from authenticated chunks through AVFoundation.
6. Days 6-7. Create the first encrypted index, a generated recovery phrase and one committed file. Use deterministic test fixtures only in tests. Reopen after a process restart.
7. Days 8-9. Implement the first vertical slice. Pick one photo, encrypt, render, lock, relaunch, recover, export and compare original bytes. Force termination before and after each commit.
8. Day 10. Demonstrate the slice offline with a wrong pattern, interrupted import and lost pattern. Review errors, set measured performance targets and schedule the rest of M1.

## Stop conditions

Pause expansion whenever restore changes a file unexpectedly, an unlocked image appears to a different vault, an edit loses its original without consent, an invitation grants unrequested access, or a local removal enters the remote deletion queue. Keep the last readable format and add a regression test before resuming.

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
