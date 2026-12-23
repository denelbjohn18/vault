# Vault

**A native, private photo and file library for iPhone and iPad.** This repository contains an implementation plan and original interface concepts. There is no runnable app or security certification yet.

Draw or tap a pattern to open one collection. Keep photos, videos, documents and notes encrypted on the device. Choose which vaults to back up, which of your own devices to sync and what a family member can see. Everyone starts with a private library.

![Original Vault phone concepts for access, library and invitation review](docs/design/phone.png)

[Read the illustrated build guide (PDF)](docs/Vault-Build-Plan.pdf)

[Full Mermaid system map](docs/system.md) · [Next sprint and ranked improvements](docs/next.md) · [74 acceptance checks](docs/backlog.md)

## Where to start

1. Read the [build sequence](docs/build-plan.md) and [editable backlog](docs/backlog.md). Work through the first ten days using generated test media.
2. Review [decision diagrams](docs/flows.md), [application architecture](docs/architecture.md), [keys and storage](docs/storage.md) and [media handling](docs/media.md) before persisting real content.
3. Use the [iPhone and iPad designs](docs/design.md) for layout and accessibility. The full [cloud plan](docs/cloud.md) separates backup, synchronization, transfer and sharing.
4. Review the [family and commercial configurations](docs/editions.md) and [release checks](docs/release.md) before a pilot. Verify a clean restore first.
5. Consult the [evidence ledger](docs/evidence.md) for sources, what REA observed, and questions a public description cannot resolve.

## First milestone

On an offline physical device, import one generated photo, lock, terminate, relaunch, recover with the saved phrase and export a byte-identical original. A canceled write must leave the last complete version readable. Then extend the same path to a Live Photo, a document and a large video.

## Scope

This independent plan uses publicly described Vaultaire 2.7.15 behavior as a feature reference. It proposes original software, data formats and visuals. It neither reads third-party backups nor depends on another developer's private services. The family build omits payment and telemetry dependencies. No application credentials, signing materials or actual media belong in this repository.

The estimated effort is 6-9 engineering weeks to a personal alpha and 16-25 weeks for the full family scope before optional improvements, independent review queues and localization labor. Device testing and design review may change the estimate.
