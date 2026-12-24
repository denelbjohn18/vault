# Vault

A proposed private photo and file library for iPhone and iPad. Each person gets an independent encrypted library and chooses what to back up, sync or share.

**Phase 1** · The native SwiftUI app uses bundled sample images and disposable practice patterns. It has no encrypted storage. Quitting the app clears all vaults. Keep real files and credentials out of this build.

![Vault on iPhone showing Welcome, import completion, Files and a shared invitation](docs/design/vault-ui/reference/overview.png)

## Run the iOS app

Open [Vault.xcodeproj](Vault.xcodeproj) in Xcode, select the **Vault** scheme and an iPhone simulator, then press **⌘R**. Choose **Begin**, tap eight different dots and repeat the pattern. Continue through the practice words and storage choice, then add two sample photos. Use **⌘U** to run the unit and interface tests.

The [Phase 1 guide](docs/phase-1.md) lists the working paths, preview limits and next engineering checks. The [design audit](docs/reviews/phase-1-design-audit.md) maps all 74 requirements to the approved handoff.

## Design and planning

For the iPhone build, use the [approved UI handoff](docs/design/vault-ui/README.md). Open the [screen browser](docs/design/vault-ui/index.html) locally to explore 31 screens, 50 additional states and 21 flows. The [iPad layout](docs/design/tablet.png) is an earlier concept.

Read the [build plan](docs/build-plan.md), explore the [system diagram](docs/system.md), or pick a task from the [feature checklist](docs/backlog.md). GitHub renders the diagrams directly. No tools are required to read the plan.

| Area | Guides |
| --- | --- |
| Interface | [Frontend prototype](docs/design/vault-ui/tour.html) · [UI manifest](docs/design/vault-ui/manifest.json) · [iPad concept and design history](docs/design.md) |
| Engineering | [Modules and stack](docs/architecture.md) · [Data flows](docs/flows.md) |
| Local data | [Keys and recovery](docs/storage.md) · [Media pipeline](docs/media.md) |
| Connected devices | [Backup, sync and sharing](docs/cloud.md) |
| Testing | [Release and distribution](docs/release.md) |

## First contribution

Start with the offline photo round trip. Import a synthetic image, lock the vault, restart, recover access and export a byte-identical copy. Verify that canceling a write preserves the last complete version.

Include the checklist ID and verification steps in each pull request. Use synthetic fixtures only. Keep personal media, recovery words, device identifiers and signing materials out of commits and issues.
