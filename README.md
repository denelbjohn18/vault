# Vault

A proposed private photo and file library for iPhone and iPad. Each person gets an independent encrypted library and chooses what to back up, sync or share.

**Streaming storage preview** · Add bundled samples, reopen the app, and recover a vault with nine words. Vault now encrypts each original separately and checks it before publishing an import. Keep personal files and real credentials out of this experimental build. There is no backup or independent security signoff.

![Vault on iPhone showing Welcome, import completion, Files and a shared invitation](docs/design/vault-ui/reference/overview.png)

## Run the iOS app

Open [Vault.xcodeproj](Vault.xcodeproj) in Xcode, select **Vault** and an iPhone simulator, then press **⌘R**. Choose **Begin**, draw a pattern with eight adjacent dots and two turns, and repeat it. Save all nine words in order, re-enter them and choose local storage. **Copy words** puts the phrase on this device’s clipboard for up to one minute. Finish setup before switching apps. Add two synthetic photos. Press **⌘U** to run the tests.

[Try recovery and export](docs/offline-vault.md) · [Streaming format and device results](docs/reviews/streaming-storage.md) · [Architecture review](docs/reviews/security-architecture.md) · [Export review and limitations](docs/reviews/offline-export.md)

The [Phase 1 guide](docs/phase-1.md) describes the preceding UI prototype. The [design audit](docs/reviews/phase-1-design-audit.md) maps all 74 requirements to the approved handoff.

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

Rehearse the offline photo round trip on signed test devices. Compare the saved Files output with its bundled PNG using the [offline guide](docs/offline-vault.md). Interrupt a write and verify that the last complete version survives.

Include the checklist ID and verification steps in each pull request. Use synthetic fixtures only. Keep personal media, recovery words, device identifiers and signing materials out of commits and issues.
