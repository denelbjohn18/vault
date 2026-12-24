# Media and file pipeline

This page describes the target feature set. See the [Phase 5 implementation and test guide](reviews/media-imports.md) for current support and limits on Photos, camera capture, folder imports, original export and streaming backups.

The [release history](https://vaultaire.app/whats-new/) defines the behavior to target. The Apple frameworks below are implementation choices for this product. The source app's exact media libraries are unknown.

## Ingest without losing originals

1. Use [PhotosPicker](https://developer.apple.com/documentation/photokit/bringing-photos-picker-to-your-swiftui-app) for selected assets and PhotoKit when the user explicitly requests full resource handling or deletion. Fetch current edits, record preserve-original intent, distinguish a still from a genuine Live Photo pair, and report any transfer conversion. No library-wide permission prompt at launch.
2. Use a document picker and coordinated security-scoped reads for Files and folders. Download placeholders, stop at access boundaries, cap expanded sizes and avoid following unexpected links. Normalize relative names, reject traversal and never silently drop an empty folder. Archive document packages with a pinned ZIP library after reviewing license and resource limits.
3. Accept drag and drop and user-initiated Paste. Reading the clipboard at launch is out of scope. For empty input show a short explanation. For duplicate content use a vault-local keyed fingerprint and compare candidate bytes when necessary. Prevent cross-vault matches.
4. Preflight storage, stream into encrypted staging and give each source its own result. Preserve a paired asset as one atomic transaction. Read back and verify every original before offering independent source cleanup. An optimized or still-only copy never qualifies for automatic cleanup. Report retained originals in Photos, Recently Deleted, Files and other cloud copies.
5. Offer portable exit by folder export and a separately encrypted archive. Let the user compare counts, byte sizes and a test restore before removing any old app. A failed export, canceled share sheet or insufficient disk leaves the original vault unchanged.

## Share Extension while locked

The first implementation can stage an unassigned delivery to an installation inbox encrypted with a dedicated intake public key. The app alone can access its Keychain-held private counterpart. For preselected routing, pass an expiring opaque deposit ticket issued during an unlocked session and bind the delivery to it. No names, gallery listing or unlock credential go in the App Group. A user without a ticket chooses the destination after unlocking and confirms. Explain that this installation inbox has a different protection boundary from a saved vault.

Use a reviewed framework envelope for a random one-use staging key. Stream provider bytes into authenticated ciphertext before the extension exits. Detect cancellation and distinguish complete deliveries from partial ones. An extension should fail visibly if its memory, provider or time budget cannot sustain the operation. Rotate the intake credential and clear orphaned pending items during local removal. Never route a delayed delivery to a newly opened unrelated vault.

## Camera, viewers and editing

| Path | Implementation and fallback |
| --- | --- |
| Camera | Adapt [AVFoundation capture](https://developer.apple.com/documentation/avfoundation/avcam-building-a-camera-app). Preview a still in memory. Save movies in protected app-only temporary storage excluded from backup. After interruption recover a valid complete clip into encrypted pending storage or report loss. Sweep leftovers on launch. |
| Images | Use ImageIO for bounded thumbnail decoding and metadata. Load full resolution on demand. Preserve orientation, animation, wide color, HDR and Live Photo resources. Apply Core Image transformations against immutable source versions. |
| Audio and video | Prototype [AVAssetResourceLoader](https://developer.apple.com/documentation/avfoundation/avassetresourceloader) against authenticated random reads. Measure seek cancellation, audio route changes and memory while backup runs. Lock invalidates playback and outstanding reads. |
| Legacy formats | Inspect container and actual codecs. Remux supported tracks before considering transcode. Benchmark a maintained, pinned decoder or remuxer for MKV, AVI and WebM. Review distribution terms, patents, size and updates before selection. Keep the original exportable even if playback fails. |
| Documents | Prefer memory-backed PDFKit and text renderers. Limit Quick Look staging to reviewed types in protected local temporary storage. Fall back to a generic tile when previews could persist. Disable remote content in Markdown. |
| Export | Offer original bytes, explicit optimized copy or a location-stripped derivative. Verify metadata on the derivative and preserve the original internally. Handle both halves of a Live Photo. Block any unsupported claim of location removal. |

## Engineering experiments before committing to scale

- Test a generated 4 GiB video at random positions under memory pressure on the oldest target phone. Set a provisional goal of less than 128 MiB incremental app memory during streaming. Profile decoded frames separately. Avoid whole-file buffers.
- Seed 10,000 mixed assets. Aim for a usable first grid within one second after successful credential verification and a local thumbnail scroll with no sustained missed frames at 60 Hz. Record median and p95 with the exact OS and device. Treat these as targets.
- Exercise a limited photo library, read-only provider, missing original, canceled iCloud fetch, no disk space, denied camera or microphone, phone call, rotation and relaunch. A failed item stays visible without blocking good items. Derive release criteria from results.
