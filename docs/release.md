# Validation, distribution and maintenance

**Version 1** · Start with the [offline candidate checks](reviews/offline-release.md), [media import results](reviews/media-imports.md) and [cross-device rehearsal](reviews/device-restore.md). The steps below for connected services apply to later versions only. Hardware validation, an independent security review, updated disclosures and a distribution decision are still open. No paid enrollment or cloud setup is part of the current build.

## Version 2 planning

Use two development iPhones and an iPad if available, at least two distinct Apple Accounts and a separate disposable device or simulator store for destructive tests. Keep real family images, signing credentials, invitation links, recovery words and device IDs out of the public repository and issues.

### Signing and environment

1. Choose a unique reverse-DNS identifier per app, its Share Extension, App Group and iCloud container. Keep separate internal and distribution test datasets. Check signed entitlements on the archive. Never commit profiles or signing keys.
2. Configure iCloud and CloudKit, push and background modes for remote changes, App Groups for sealed intake, and local network and Bonjour declarations for direct transfer. Enable Associated Domains for invitation links only once the owned domain and association file are deployed. Provide camera, microphone, Photos and network purpose text at point of use.
3. Define opaque records for encrypted objects, manifest roots, change batches, access envelopes, published copies, contribution inboxes and signed revocations. Test container roles with independent accounts. Keep read-only owner material separate from writable inboxes. Index only the fields needed for safe routing.
4. Exercise a clean development environment, deploy the verified schema to production before external pilots, then smoke-test a production build with synthetic files. Use additive, backward-compatible changes and version readers. [CloudKit environments](https://developer.apple.com/icloud/cloudkit/designing/) and [Apple's testing guide](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitQuickStart/TestingYourApp/TestingYourApp.html) explain the distinction.
5. Pin package versions, review dependencies, permissions, required-reason APIs and privacy manifests. Confirm telemetry and payment adapters are absent from the family archive. Provide an in-app privacy notice, local deletion and a plain-language explanation of cloud retention.

### Distribution choices

| Route | Use | What to plan for |
| --- | --- | --- |
| Xcode | Developer prototype | Use a physical device early for Keychain, data protection, camera, capture, push and iCloud. A free team is limited. Do not entrust the only copy of media to a temporary build. |
| Ad Hoc | Recommended for a stable small family group | [Register devices](https://developer.apple.com/help/account/devices/devices-overview/) privately. Apple allows up to 100 per device family per membership year. Use a signed archive and a supported installation path. Track the actual profile expiry. |
| TestFlight | Usability testing with invited friends | [External builds](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/) require review for the first external group build and expire after 90 days. Plan migration before expiry. |
| Unlisted App Store | Optional long-term updates | [Request an unlisted release](https://developer.apple.com/support/unlisted-app-distribution/) for a finished app. Approval is discretionary. Anyone with the link can install it. Installation gives no key to anyone's vault. |

Budget [US$99 per year or local equivalent](https://developer.apple.com/programs/whats-included/) for Apple Developer Program membership. Additional costs include iCloud capacity, public database usage, a link domain and independent review. Recheck price, quotas and [SDK submission requirements](https://developer.apple.com/app-store/submitting/) at release. No billing or developer enrollment is part of this plan.

For Ad Hoc, privately gather consenting device identifiers, register them, regenerate the distribution profile, archive the app in Xcode, export for registered devices and install through Xcode or Apple Configurator. Test the upgrade over an existing installation with the same app identity and Keychain entitlements. Calendar reminders 60 and 30 days before the actual [signing expiry](https://developer.apple.com/videos/play/wwdc2019/304/). Renew and reinstall in place while the old app still runs. Never instruct a family member to uninstall their only local copy.

Before any TestFlight or store upload, complete Apple's [export compliance assessment](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/). Review a bundled Argon2id implementation separately from OS-only crypto using [Apple's documentation table](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/). Do not assume an exemption. For review, document hidden collections, entry modes, alternate icons and destructive behavior, with a disposable demonstration. Check [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) for accurate metadata, related icons and privacy disclosures.

## Test plan and decisions to ship

| Stage | Test fixtures and exit criteria |
| --- | --- |
| Every change | Build both targets, enforce Swift concurrency checks, validate credential and format vectors, run lock, transaction and merge tests. Review newly introduced dependencies and privacy effects. |
| Nightly | Exercise resets and interruptions with synthetic libraries, duplicates, paired media, large movies, corrupt records and stale migrations. Compare authenticated item digests and full folder relationships. |
| Device candidate | Test lowest supported OS and a current OS, iPhone and iPad, reduced storage, limited Photos access, multiple windows, cold start, microphone denial, app switcher, display capture, face-down lock and background scheduling. |
| Cloud candidate | Use accounts A and B plus two A devices. Cross-check default privacy, intentional sharing, read-only restrictions, suspended contributions, removal while offline, peer rejoin, network failure, iCloud sign-out, quota limits and production roles. |
| Family pilot | Rehearse a full archive restore and CloudKit restore onto fresh hardware. Have a non-developer complete access, import, restore and revocation with only the in-app guide. Inspect a synthetic release archive independently. |

Block release for unexplained byte differences, irreversible loss without consent, exposed secrets, unauthorized disclosure, silent cloud overwrite or unrecoverable upgrades. Reproduce, fix and add a regression test. Document non-blocking limitations in the release notes. Store results as build, OS, device class, fixture ID, expected and actual result, without account identifiers.

## Maintenance and exit

Keep a recovery reader for the last released format. During migration, upgrade copies first, verify, switch generations and retain rollback data until checks pass. A rollback reader must refuse unknown writable formats. Pause a bad sync release with a per-device switch, preserve all copies, and publish a compatible repair before resuming. Repeat the full restore exercise quarterly and before each signing renewal.

For portable archives, use a versioned encrypted manifest, independently wrapped archive key, verified chunks, total lengths and folder counts. The owner takes the encrypted archive and recovery material to separate safe locations. Supply a separately tested offline reader before claiming a durable exit. No private signing credentials or active server should be necessary for an archive restore.
