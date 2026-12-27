import Testing
import UIKit
@testable import Vault

@MainActor
struct ThumbnailCacheTests {
    private let installation = BackupRestoreTests.Installation()
    private let pattern = [0, 1, 2, 3, 4, 9, 14, 19]
    private let words = "one two three four five six seven eight nine"

    private func create(_ store: OfflineStore) async throws -> SampleLibrary {
        let opened = try await store.create(pattern: pattern, words: words,
                                            catalog: PropertyListEncoder().encode(LibraryCatalog()))
        return try SampleLibrary(store: store, opened: opened)
    }

    private func photo(_ number: Int, in library: SampleLibrary) throws -> MediaSource {
        let url = try #require(Bundle.main.url(forResource: "fixture-\(number)", withExtension: "png"))
        return try MediaStaging(reservation: library.reserveImport()).copy(url, name: "Photo.png", typeIdentifier: "public.png")
    }

    private func preview(_ library: SampleLibrary, viewing: Bool = false) async throws -> CGImage {
        let length = try #require(library.lengths[13])
        let image = try await PreviewDecoder.shared.preview(library: library, id: 13, length: length,
                                                            viewing: viewing, pdf: false)
        return try #require(image)
    }

    @Test func overlappingLoadsShareOnlyThumbnailsAndRespectEviction() async throws {
        defer { installation.cleanup() }
        let library = try await create(installation.launch())
        try await library.importMedia([photo(1, in: library)], to: nil)
        async let grid = preview(library)
        async let strip = preview(library)
        let (first, second) = try await (grid, strip)
        #expect(first === second)
        #expect(max(first.width, first.height) <= 320)
        let full = try await preview(library, viewing: true)
        #expect(full !== first)
        let again = try await preview(library)
        #expect(again === first)
        let cancelled = Task { @MainActor in try await preview(library) }
        cancelled.cancel()
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        library.clearThumbnails()
        let refreshed = try await preview(library)
        #expect(refreshed !== first)
    }

    @Test func directStoreLockDropsCacheEvenIfLibraryIsRetained() async throws {
        defer { installation.cleanup() }
        let store = installation.launch()
        let opened = try await store.create(pattern: pattern, words: words,
                                            catalog: PropertyListEncoder().encode(LibraryCatalog()))
        let library = try SampleLibrary(store: store, opened: opened)
        try await library.importMedia([photo(1, in: library)], to: nil)
        _ = try await preview(library)
        let cacheReleased = { [weak cache = store.thumbnails(for: opened.handle)] in cache == nil }
        #expect(!cacheReleased())
        store.lock()
        #expect(cacheReleased())
        #expect(library.thumbnailRevision(13) == nil)
        await #expect(throws: StoreError.locked) { try await preview(library) }
    }

    @Test func deletionRejectsLateResultsEvenWhenNameLengthAndIDRepeat() async throws {
        defer { installation.cleanup() }
        let library = try await create(installation.launch())
        try await library.importMedia([photo(1, in: library)], to: nil)
        let original = try await preview(library)
        let revision = try #require(library.thumbnailRevision(13))
        try await library.moveToTrash([13])
        let trashed = try await preview(library)
        #expect(trashed === original)
        try await library.deletePermanently([13])
        #expect(library.thumbnailRevision(13) == nil)
        try await library.importMedia([photo(1, in: library)], to: nil)
        let replacement = try #require(library.thumbnailRevision(13))
        #expect(revision != replacement)
        #expect(throws: StoreError.unavailable) {
            try library.cacheThumbnail(original, id: 13, revision: revision)
        }
        #expect(try library.cachedThumbnail(13, revision: replacement) == nil)
        let reloaded = try await preview(library)
        #expect(reloaded !== original)
    }

    @Test func backgroundLockAndSwitchRejectOldResultsAndClearOnReopen() async throws {
        defer { installation.cleanup() }
        let store = installation.launch()
        let session = VaultSession(store: store)
        let first = try await create(store)
        try await first.importMedia([photo(1, in: first)], to: nil)
        store.lock()
        session.unlock(pattern)
        await session.operation?.value
        guard case .library(let library, _) = session.route else { throw StoreError.locked }
        let image = try await preview(library)
        let revision = try #require(library.thumbnailRevision(13))
        let length = try #require(library.lengths[13])
        session.showBackup()
        session.enterBackground()
        #expect(!library.isUnlocked && library.lengths.isEmpty)
        #expect(throws: StoreError.unavailable) {
            try library.cacheThumbnail(image, id: 13, revision: revision)
        }
        let opened = try await store.create(pattern: [20, 21, 22, 23, 24, 19, 14, 9],
                                            words: "zero two three four five six seven eight nine",
                                            catalog: PropertyListEncoder().encode(LibraryCatalog()))
        let sibling = try SampleLibrary(store: store, opened: opened)
        try await sibling.importMedia([photo(2, in: sibling)], to: nil)
        let other = try await preview(sibling)
        #expect(other !== image)
        await #expect(throws: StoreError.locked) {
            try await PreviewDecoder.shared.preview(library: library, id: 13, length: length,
                                                     viewing: false, pdf: false)
        }
        session.unlock(pattern)
        await session.operation?.value
        guard case .library(let reopened, _) = session.route else { throw StoreError.locked }
        #expect(reopened.thumbnailRevision(13) == revision)
        #expect(try reopened.cachedThumbnail(13, revision: revision) == nil)
        #expect(sibling.thumbnailRevision(13) == nil)
        session.lock()
    }

    @Test func originalCheckEvictsDamagedStillAndRejectsLateInsert() async throws {
        defer { installation.cleanup() }
        let library = try await create(installation.launch())
        try await library.importMedia([photo(1, in: library)], to: nil)
        let image = try await preview(library)
        let revision = try #require(library.thumbnailRevision(13))
        let files = try installation.files()
        let object = try #require(files.first { $0.key.hasSuffix(revision.uuidString) })
        let url = installation.root.appending(path: object.key)
        try FileManager.default.removeItem(at: url)
        try await library.checkOriginals()
        #expect(library.thumbnailRevision(13) == nil)
        #expect(throws: StoreError.unavailable) {
            try library.cacheThumbnail(image, id: 13, revision: revision)
        }
        try object.value.write(to: url)
        try await library.checkOriginals()
        #expect(try library.cachedThumbnail(13, revision: revision) == nil)
    }
}
