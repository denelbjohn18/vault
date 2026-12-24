import Photos
import Testing
import UniformTypeIdentifiers
@testable import Vault

struct LivePhotoImportTests {
    @Test func prefersOriginalPairAndAcceptsMatchingFullSizePair() throws {
        let pair = try LivePhotoImport.indices(in: [.fullSizePhoto, .pairedVideo, .fullSizePairedVideo,
                                                     .adjustmentData, .photo])
        #expect(pair.still == 4 && pair.motion == 1)
        let current = try LivePhotoImport.indices(in: [.fullSizePairedVideo, .adjustmentBasePhoto, .fullSizePhoto])
        #expect(current.still == 2 && current.motion == 0)
    }

    @Test func rejectsMissingMismatchedAndAmbiguousResources() {
        let invalid: [[PHAssetResourceType]] = [
            [], [.photo], [.pairedVideo], [.photo, .video], [.photo, .fullSizePairedVideo],
            [.fullSizePhoto, .pairedVideo], [.photo, .pairedVideo, .pairedVideo]
        ]
        for types in invalid {
            #expect(throws: StoreError.unavailable) { try LivePhotoImport.indices(in: types) }
        }
    }

    @MainActor @Test func unavailableLivePhotoNeverFallsBackToStillPreview() async throws {
        let folder = try TransferFolder()
        let url = folder.url.appending(path: "preview.jpg")
        try Data([1, 2, 3]).write(to: url)
        let provider = NSItemProvider()
        provider.registerFileRepresentation(forTypeIdentifier: UTType.jpeg.identifier,
                                            fileOptions: [], visibility: .all) { complete in
            complete(url, false, nil)
            return nil
        }
        provider.registerDataRepresentation(forTypeIdentifier: UTType.livePhoto.identifier,
                                            visibility: .all) { complete in
            complete(nil, StoreError.unavailable)
            return nil
        }
        await #expect(throws: (any Error).self) {
            try await MediaSelection.photos([provider]).prepare(limit: 2)
        }
        #expect(try Data(contentsOf: url) == Data([1, 2, 3]))
    }
}
