# Validation, distribution and maintenance

## Build and validate now

Finish the native SwiftUI app on iPhone and iPad. Keep the app free and offline with portable, encrypted Files backups. Use the simulator, synthetic media and local build checks. Resume hardware checks separately when requested. Neither membership nor a backend is needed to continue implementation. A GitHub checkout is source code. A downloaded IPA alone does not install the official build on a relative’s phone.

- Start with the [manual device checklist](reviews/manual-device-checks.md). Complete the [offline checks](reviews/offline-release.md), [media tests](reviews/media-imports.md) and [cross-device recovery rehearsal](reviews/device-restore.md). Verify the upgrade with a backup from the previous build. Do not uninstall a vault as an upgrade step.
- Keep preview warnings, the fallback for unsupported media and honest limitations on deletion, recovery and exports. Keep personal media out of the preview until device tests and independent security review pass.
- Record the tested Xcode and simulator versions. The [CI workflow](../.github/workflows/ios.yml) selects Xcode 26.6, the version in the [passing main build](https://github.com/denelbjohn18/vault/actions/runs/51665725833). Recheck the selected version when the hosted image changes. Local [Personal Team signing](https://developer.apple.com/help/account/basics/about-your-developer-account/) is for device testing. Profiles expire after seven days.

## Before sharing outside development

The official app is free for adults aged 18 and over. Denel B John publishes as an individual in India and receives privacy requests at **vault@denelbjohn.in**. Review the Indian law and competent Mumbai court provisions with the mandatory local rights exceptions. Complete the [publication review](legal/publication-review.md), including support handling, complaint response, retention, languages, providers, transfers and appropriate incident response. Review any obligations of the existing support address and public repository separately from release timing.

Use the actual first-sharing date in both approved documents, including if the first recipient is a private tester. Remove draft markers only after approval. Rebuild and compare bundled copies with the approved sources using the [disclosure checks](legal/release-checklist.md). Verify privacy behavior with the signed build. Record independent review findings, fixes and retests against the actual candidate.

## Apple distribution later

Friends and family should install entirely on their own phones or tablets. Once the publisher has an eligible Apple Developer Program membership, plan an invited [TestFlight beta](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/) with the applicable external review, followed by an App Store release for ongoing updates. Plan the transition before beta builds expire. No paid enrollment, uploads or cloud setup are part of current development.

1. Set up the distribution identity, App Store Connect record, provisioning and review information. Use disposable examples to explain hidden libraries and entry, recovery, export and deletion. Verify updates preserve app identity, Keychain access and encrypted files.
2. Publish and test stable URLs for the approved disclosures. Add an accessible in-app policy link and keep the bundled offline copy. Complete [App Privacy](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/) for the actual build. Complete the [age questionnaire and applicable override](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/) consistently with the 18+ minimum.
3. Complete the [encryption export assessment](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/) and any required documentation before upload. Set `ITSAppUsesNonExemptEncryption` based on that determination. Review the short app terms against [Apple’s standard EULA](https://developer.apple.com/help/app-store-connect/manage-app-information/provide-a-custom-license-agreement/), which applies by default. No custom EULA has been selected. The Apache license covers the source code separately.
4. Validate the actual distribution archive and export. Check the signature, permitted signer, app and team identifiers, distribution profile, certificate and profile expiry, entitlements and absence of development debugging access. Run `--require-final-disclosures` against the rebuilt archive. The current [checker](../scripts/check-release.py) checks bundle contents by default. Its `--development-signed` mode checks development signing only. Add a route-specific distribution check once the route and credentials exist.
5. Verify the install, upgrade and restore on devices using the intended distribution channel. Keep an earlier compatible backup, and keep all signing material out of the repository.

## Public repository upkeep

Provide [private security reporting](../SECURITY.md), preserve [credits and licensing boundaries](legal/notices.md), and add project attribution separately once ownership is confirmed. Keep the Apache license text intact. Contributor guidance, templates, a change log and versioned release tags are useful maintenance work.

## Version 2 planning

Use two development iPhones and an iPad if available, at least two distinct Apple Accounts and a separate disposable device or simulator store for destructive tests. Keep real family images, signing credentials, invitation links, recovery words and device IDs out of the public repository and issues.

### Signing and environment

1. Choose a unique reverse-DNS identifier per app, its Share Extension, App Group and iCloud container. Keep separate internal and distribution test datasets. Check signed entitlements on the archive. Never commit profiles or signing keys.
2. Configure iCloud and CloudKit, push and background modes for remote changes, App Groups for sealed intake, and local network and Bonjour declarations for direct transfer. Enable Associated Domains for invitation links only once the owned domain and association file are deployed. Provide camera, microphone, Photos and network purpose text at point of use.
3. Define opaque records for encrypted objects, manifest roots, change batches, access envelopes, published copies, contribution inboxes and signed revocations. Test container roles with independent accounts. Keep read-only owner material separate from writable inboxes. Index only the fields needed for safe routing.
4. Exercise a clean development environment, deploy the verified schema to production before external pilots, then smoke-test a production build with synthetic files. Use additive, backward-compatible changes and version readers. [CloudKit environments](https://developer.apple.com/icloud/cloudkit/designing/) and [Apple's testing guide](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitQuickStart/TestingYourApp/TestingYourApp.html) explain the distinction.
5. Pin package versions, review dependencies, permissions, required-reason APIs and privacy manifests. Confirm telemetry and payment adapters are absent from the family archive. Provide an in-app privacy notice, local deletion and a plain-language explanation of cloud retention.

## Test plan across releases

| Stage | Test fixtures and exit criteria |
| --- | --- |
| Every change | Build both targets, enforce Swift concurrency checks, validate credential and format vectors, run lock, transaction and merge tests. Review newly introduced dependencies and privacy effects. |
| Nightly | Exercise resets and interruptions with synthetic libraries, duplicates, paired media, large movies, corrupt records and stale migrations. Compare authenticated item digests and full folder relationships. |
| Device candidate | Test lowest supported OS and a current OS, iPhone and iPad, reduced storage, limited Photos access, multiple windows, cold start, microphone denial, app switcher, display capture, face-down lock and background scheduling. |
| Cloud candidate | Use accounts A and B plus two A devices. Cross-check default privacy, intentional sharing, read-only restrictions, suspended contributions, removal while offline, peer rejoin, network failure, iCloud sign-out, quota limits and production roles. |
| Family pilot | Rehearse a full offline archive restore onto fresh hardware. Have a non-developer complete access, import, recovery and restore with only the in-app guide. Add CloudKit restore and revocation only for connected versions. Inspect a synthetic release archive independently. |

Block release for unexplained byte differences, irreversible loss without consent, exposed secrets, unauthorized disclosure, silent cloud overwrite or unrecoverable upgrades. Reproduce, fix and add a regression test. Document non-blocking limitations in the release notes. Store results as build, OS, device class, fixture ID, expected and actual result, without account identifiers.

## Maintenance and exit

Keep a recovery reader for the last released format. During migration, upgrade copies first, verify, switch generations and retain rollback data until checks pass. A rollback reader must refuse unknown writable formats. Pause a bad sync release with a per-device switch, preserve all copies, and publish a compatible repair before resuming. Repeat the full restore exercise quarterly and before each signing renewal.

For portable archives, use a versioned encrypted manifest, independently wrapped archive key, verified chunks, total lengths and folder counts. The owner takes the encrypted archive and recovery material to separate safe locations. Supply a separately tested offline reader before claiming a durable exit. No private signing credentials or active server should be necessary for an archive restore.
