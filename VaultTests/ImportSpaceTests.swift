import Foundation
import os
import Testing
@testable import Vault

struct ImportSpaceTests {
    private let photo = MediaMetadata(name: "Photo.jpg", typeIdentifier: "public.jpeg")

    @Test func estimatesIncludePerChunkTagsAndAllocationRounding() throws {
        let chunk = UInt64(StreamResource.chunkSize)
        #expect(try ImportSpace.fileBytes(0) == 0)
        #expect(try ImportSpace.fileBytes(4096 - 16) == 4096)
        #expect(try ImportSpace.fileBytes(4096 - 15) == 8192)
        #expect(try ImportSpace.fileBytes(chunk + 4096 - 16) == chunk + 8192)
        #expect(throws: StoreError.tooLarge) { try ImportSpace.fileBytes(.max) }
    }

    @Test func checksOneCopyAcrossSelectionBeforeReadingNextItem() throws {
        let available = ImportSpace.slotBytes(catalogSize: 0, resources: 0) + 4096
        let staging = try MediaStaging(space: ImportSpace { _ in available })
        let first = try staging.copy(.legacy(Data([1])), metadata: photo)
        let second = ResourceInput.chunks(1) { _, _ in
            Issue.record("A rejected item was read")
            return Data([2])
        }
        #expect(throws: InsufficientImportSpace.self) { try staging.copy(second, metadata: photo) }
        #expect(try first.read(offset: 0, count: 1) == Data([1]))
    }

    @Test func rejectsWholeFolderBeforeCopyingFirstFile() async throws {
        let folder = try TransferFolder()
        for name in ["one.jpg", "two.jpg"] {
            try Data([1]).write(to: folder.url.appending(path: name))
        }
        let available = ImportSpace.slotBytes(catalogSize: 0, resources: 0) + 4096
        await #expect(throws: InsufficientImportSpace.self) {
            try await FolderImport.prepare(folder.url, limit: 2, space: ImportSpace { _ in available }) { _, total in
                if total != nil { Issue.record("Started copying before checking the whole folder") }
            }
        }
    }

    @Test @MainActor func rechecksLivePhotoBeforeWritesAndAllowsRetry() async throws {
        let installation = BackupRestoreTests.Installation()
        defer { installation.cleanup() }
        let available = OSAllocatedUnfairLock<UInt64?>(initialState: 65_536)
        let store = OfflineStore(root: installation.root, service: installation.service,
                                 importSpace: ImportSpace { _ in available.withLock { $0 } })
        let opened = try await store.create(pattern: [0, 1, 2, 3, 4, 9, 14, 19],
                                            words: "one two three four five six seven eight nine",
                                            catalog: PropertyListEncoder().encode(LibraryCatalog()))
        let library = try SampleLibrary(store: store, opened: opened)
        let staging = try MediaStaging(reservation: library.reserveImport(), space: ImportSpace { _ in nil })
        let still = try staging.copy(.legacy(Data([1])), metadata: photo)
        let movie = MediaMetadata(name: "Motion.mov", typeIdentifier: "com.apple.quicktime-movie")
        let video = try staging.copy(.legacy(Data(repeating: 2, count: 128 * 1024)), metadata: movie)
        let pair = try still.paired(with: video)
        let before = try installation.files()
        await #expect(throws: InsufficientImportSpace.self) { try await library.importMedia([pair], to: nil) }
        #expect(try installation.files() == before)
        #expect(library.samples.isEmpty && !library.saving)
        available.withLock { $0 = 90_000 } // Enough for the catalog, too little for a second video copy.
        try await library.importMedia([pair], to: nil)
        #expect(library.samples == [13])
        #expect(library.lengths == [13: 1, 14: 128 * 1024])

        available.withLock { $0 = 0 }
        await #expect(throws: InsufficientImportSpace.self) { try await library.add([1], to: nil) }
        #expect(await library.change { $0.favorites.insert(13) })
        available.withLock { $0 = nil } // Unknown capacity still allows a verified save.
        try await library.add([1], to: nil)
        #expect(library.samples == [13, 1])
    }
}
