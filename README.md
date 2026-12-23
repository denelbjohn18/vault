# Vault

A proposed private photo and file library for iPhone and iPad. Each person gets an independent encrypted library and chooses what to back up, sync or share.

**Project status** · Design and planning. There is no Xcode project or installable app yet. The encryption design has not been independently reviewed.

![Early iPhone concepts for access, browsing and sharing](docs/design/phone.png)

## Start here

Read the [build plan](docs/build-plan.md), explore the [system diagram](docs/system.md), or pick a task from the [feature checklist](docs/backlog.md). GitHub renders the diagrams directly. No tools are required to read the plan.

| Area | Guides |
| --- | --- |
| Interface | [Phone and tablet mockups](docs/design.md) |
| Engineering | [Modules and stack](docs/architecture.md) · [Data flows](docs/flows.md) |
| Local data | [Keys and recovery](docs/storage.md) · [Media pipeline](docs/media.md) |
| Connected devices | [Backup, sync and sharing](docs/cloud.md) |
| Testing | [Release and distribution](docs/release.md) |

## First contribution

Start with the offline photo round trip. Import a synthetic image, lock the vault, restart, recover access and export a byte-identical copy. Verify that canceling a write preserves the last complete version.

Include the checklist ID and verification steps in each pull request. Use synthetic fixtures only. Keep personal media, recovery words, device identifiers and signing materials out of commits and issues.
