import Foundation
import Testing
@testable import Vault

@MainActor
struct SingleEncryptionTests {
    private let installation = BackupRestoreTests.Installation()
    private let pattern = [0, 1, 2, 3, 4, 9, 14, 19]
    private let info = MediaMetadata(name: "File.bin", typeIdentifier: "public.data")

    private func create(_ store: OfflineStore) async throws -> OpenedVault {
        try await store.create(pattern: pattern, words: "one two three four five six seven eight nine",
                               catalog: PropertyListEncoder().encode(LibraryCatalog()))
    }

    @Test func adoptsSameEncryptedFileAndRejectsOverlappingSelections() async throws {
        defer { installation.cleanup() }
        let store = installation.launch()
        let library = try SampleLibrary(store: store, opened: await create(store))
        let stage = try MediaStaging(reservation: library.reserveImport())
        let payload = Data(repeating: 6, count: StreamResource.chunkSize + 1)
        let file = try stage.copy(.legacy(payload), metadata: info)
        let competing = try MediaStaging(reservation: library.reserveImport()).copy(.legacy(Data()), metadata: info)
        let sealed = try Data(contentsOf: file.stagedURL)
        let vault = try #require(store.currentVaultID)
        let path = StorageFiles(root: installation.root).object(vault, file.object.revision)
        try await library.importMedia([file], to: nil)
        #expect(try Data(contentsOf: path) == sealed)
        #expect(!FileManager.default.fileExists(atPath: file.stagedURL.path))
        #expect(library.thumbnailRevision(13) == file.object.revision)
        await #expect(throws: StoreError.corrupt) { try await library.importMedia([competing], to: nil) }
        #expect(library.samples == [13])
        let end = UInt64(payload.count)
        #expect(try await library.read(13, range: end-2..<end) == Data([6, 6]))
    }

    @Test func tamperingDuringReviewRejectsEntireBatch() async throws {
        defer { installation.cleanup() }
        let store = installation.launch()
        let library = try SampleLibrary(store: store, opened: await create(store))
        try await library.add([1], to: nil)
        let before = try installation.files()
        let stage = try MediaStaging(reservation: library.reserveImport())
        let first = try stage.copy(.legacy(Data([1])), metadata: info)
        let last = try stage.copy(.legacy(Data([2])), metadata: info)
        try Data(contentsOf: first.stagedURL).write(to: last.stagedURL)
        await #expect(throws: StoreError.corrupt) { try await library.importMedia([first, last], to: nil) }
        store.lock()
        let reopened = try SampleLibrary(store: store, opened: await store.unlock(pattern: pattern))
        #expect(reopened.samples == [1])
        #expect(try installation.files() == before)
    }

    @Test func cancellationAfterVerificationPreservesReviewForRetry() async throws {
        defer { installation.cleanup() }
        let store = installation.launch()
        let opened = try await create(store)
        let library = try SampleLibrary(store: store, opened: opened)
        let source = try MediaStaging(reservation: library.reserveImport()).copy(.legacy(Data([9])), metadata: info)
        let next = LibraryCatalog(samples: [13], media: [13: info])
        let bytes = try PropertyListEncoder().encode(next)
        let writer = Task {
            try await store.save(handle: opened.handle, catalog: bytes, staged: [13: source]) { step in
                if case .catalogVerified = step { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await #expect(throws: StoreError.locked) { try await writer.value }
        #expect(try source.read(offset: 0, count: 1) == Data([9]))
        try await library.importMedia([source], to: nil)
        #expect(try await library.read(13, range: 0..<1) == Data([9]))
    }

    @Test func outOfSpaceAfterLinkKeepsCameraReviewAndAllowsSameFileRetry() async throws {
        defer { installation.cleanup() }
        let store = installation.launch()
        let opened = try await create(store)
        let library = try SampleLibrary(store: store, opened: opened)
        let stage = try MediaStaging(reservation: library.reserveImport())
        let file = try stage.copy(.legacy(Data([9, 7])), metadata: info)
        let bytes = try PropertyListEncoder().encode(LibraryCatalog(samples: [13], media: [13: info]))
        await #expect(throws: StoreError.unavailable) {
            try await store.save(handle: opened.handle, catalog: bytes, staged: [13: file]) { step in
                if case .resourceVerified = step { throw CocoaError(.fileWriteOutOfSpace) }
            }
        }
        #expect(library.samples.isEmpty)
        #expect(try await file.readPreview(0..<2) == Data([9, 7]))
        try await library.importMedia([file], to: nil)
        #expect(library.thumbnailRevision(13) == file.object.revision)
        #expect(try await library.read(13, range: 0..<2) == Data([9, 7]))
    }

    @Test func cannotAdoptAnotherVaultOrUnboundScratchData() async throws {
        let other = BackupRestoreTests.Installation()
        defer { installation.cleanup(); other.cleanup() }
        let store = installation.launch()
        let first = try SampleLibrary(store: store, opened: await create(store))
        let sibling = other.launch()
        let second = try SampleLibrary(store: sibling, opened: await create(sibling))
        let source = try MediaStaging(reservation: first.reserveImport()).copy(.legacy(Data([9])), metadata: info)
        let scratch = try MediaStaging().copy(.legacy(Data([7])), metadata: info)
        let before = try other.files()
        await #expect(throws: StoreError.locked) { try await second.importMedia([source], to: nil) }
        await #expect(throws: StoreError.corrupt) { try await second.importMedia([scratch], to: nil) }
        #expect(try other.files() == before)
        try await first.importMedia([source], to: nil)
    }

    @Test func lockMidVerificationRevokesReviewAndRejectsReplay() async throws {
        defer { installation.cleanup() }
        let store = installation.launch()
        let opened = try await create(store)
        let library = try SampleLibrary(store: store, opened: opened)
        let stage = try MediaStaging(reservation: library.reserveImport())
        let file = try stage.copy(.legacy(Data(repeating: 7, count: 2 << 20)), metadata: info)
        let bytes = try PropertyListEncoder().encode(LibraryCatalog(samples: [13], media: [13: info]))
        await #expect(throws: StoreError.locked) {
            try await store.save(handle: opened.handle, catalog: bytes, staged: [13: file]) { step in
                if case .chunk = step { store.lock() }
            }
        }
        #expect(throws: StoreError.locked) { try file.read(offset: 0, count: 1) }
        let reopened = try SampleLibrary(store: store, opened: await store.unlock(pattern: pattern))
        #expect(reopened.samples.isEmpty)
        await #expect(throws: StoreError.locked) { try await reopened.importMedia([file], to: nil) }
        #expect(throws: StoreError.locked) { try stage.copy(.legacy(Data([2])), metadata: info) }
    }
}
