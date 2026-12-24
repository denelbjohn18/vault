# Offline export of synthetic originals

This page covers an earlier sample-only milestone. See the [Phase 5 implementation and test guide](media-imports.md) for selected Photos and Files imports, original export and streaming backups.

The [iPhone handoff](../design/vault-ui/flows.md#f13--create-a-shared-link) uses Share for link setup. The [native app](../../Vault/LibraryView.swift) keeps the entry points on screens 16 and 19 and opens a [local export review](../../Vault/ExportReview.swift). This is a proposed addition to the handoff. V037 and V074 still have open requirements.

## What the owner sees

| Action | Expected result | UI test identifier |
| --- | --- | --- |
| Share in the viewer | Review the current item, including after swiping or using the filmstrip. | `export.viewer` |
| Share selection | Review only checked items, in grid order. Empty selections disable the action. | `export.selection` |
| Cancel on review | Return to the same viewer or selection, without opening Files. | `export.cancel` |
| Export to Files | Open the system destination picker. Choose a local folder for offline use. | `export.commit` |
| Cancel in Files | Show “export canceled.” An error or short result shows “export incomplete.” Check for partial copies before retrying. | System action |
| Review again | Show the same selection and warnings. Export requires another tap. | `export.retry` |
| Done | Return to the viewer or selection after the result. | `export.done` |

The review shows the PNG previews, suggested names such as `Sample-10.png`, and whether Image I/O reports GPS tags or camera make or model anywhere in the selection. These generated names omit vault titles. A provider can rename a file. Sample 3 is a still video poster. An unreadable or missing original blocks the entire selection.

## Privacy and limits

The gallery and export use the unlocked library’s stored bytes. The export passes the exact PNG data through [SwiftUI’s file exporter](https://developer.apple.com/documentation/swiftui/view/fileexporter%28ispresented%3Aitems%3Acontenttypes%3Aoncompletion%3Aoncancellation%3A%29) using an in-memory transfer representation. Vault creates no plaintext staging files and saves no destination path. The export session drops access to the bytes on completion, cancellation, dismissal, backgrounding or loss of protected data. Locking cannot recall data already delivered to the system or a file provider. Providers can cache, sync or retain copies. A successful result counts the URLs reported by Files. It does not verify the destination contents.

All embedded metadata stays intact. The tag checks cannot rule out other identifiers or locations. Metadata removal, optimization, video export, folder trees, share sheets and link creation remain outside this synthetic PNG flow.

## Packaging

The app and release archive disable Xcode PNG compression and text stripping for the standalone originals. Otherwise a comparison against only the app bundle could accept Xcode’s re-encoded images. A regression test compares the digest of the 12 exported files, concatenated in numeric order, against the digest of the repository sources.

## Validation

[ExportTests](../../VaultTests/ExportTests.swift) cover selection order, missing data, cancellation, incomplete results, revoked reads and late callbacks. On iOS 18.2 and later they also compare the transfer representation with the input bytes. A separate macOS in-memory check matched all 12 PNGs and suggested names against the synthetic fixtures and confirmed cancellation blocked subsequent reads.

The iPad simulator passed both cancellation and a [verified local save](../offline-vault.md#validation) to On My iPad.

For device testing, use a disposable vault and an empty local destination. Import the samples, lock, relaunch, recover and open Poppy field. Check “review export.” and `Sample-10.png`. Cancel each step separately and confirm the viewer stays on the same image. Save one file, then a selection in a different folder. Compare each delivered file byte for byte with the corresponding bundled `fixture-N.png`. Check the original again after unlocking. Repeat with large text, VoiceOver and a full destination. Background the app during review and again during the picker. Check for a covered switcher snapshot, a locked return, no resumed export and no plaintext leftovers in app storage. Inspect the destination separately for copies already handed off.
