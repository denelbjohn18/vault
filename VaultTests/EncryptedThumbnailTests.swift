import Foundation
import os
import Testing
@testable import Vault

@MainActor
struct EncryptedThumbnailTests {
    private let install = BackupRestoreTests.Installation()
    private let pattern = [0, 1, 2, 3, 4, 9, 14, 19]
    private let previews = ThumbnailFiles(root: URL.temporaryDirectory.appending(path: UUID().uuidString),
                                          space: ImportSpace { _ in 100 << 20 })

    private func cleanup() {
        install.cleanup()
        try? FileManager.default.removeItem(at: previews.root)
    }

    private func create(_ store: OfflineStore) async throws -> SampleLibrary {
        let opened = try await store.create(pattern: pattern, words: "one two three four five six seven eight nine",
                                            catalog: PropertyListEncoder().encode(LibraryCatalog()))
        return try SampleLibrary(store: store, opened: opened)
    }

    private func browse(_ library: SampleLibrary, id: Int) async throws {
        let length = try #require(library.lengths[id])
        let image = try await PreviewDecoder.shared.preview(library: library, id: id, length: length,
                                                            viewing: false, pdf: false)
        #expect(image != nil)
        #expect(max(image?.width ?? 0, image?.height ?? 0) <= 320)
    }

    @Test func encryptedPreviewSurvivesReopenRejectsSwapsAndEvictsOnPurge() async throws {
        defer { cleanup() }
        let store = OfflineStore(root: install.root, service: install.service, previews: previews)
        let library = try await create(store)
        try await library.add([1, 2], to: nil)
        await library.thumbnailWork?.value
        let vault = try #require(store.currentVaultID)
        let revision = try #require(library.thumbnailRevision(1))
        let path = previews.url(vault, revision)
        let sealed = try Data(contentsOf: path)
        let decoded = try #require(await library.savedThumbnail(1, revision: revision))
        #expect(ThumbnailFiles.decode(decoded) != nil)
        #expect(ThumbnailFiles.decode(sealed) == nil)
        store.lock()
        #expect(await library.savedThumbnail(1, revision: revision) == nil)
        let opened = try await store.unlock(pattern: pattern)
        let next = try SampleLibrary(store: store, opened: opened)
        try await browse(next, id: 1)
        #expect(try Data(contentsOf: path) == sealed)
        let other = try #require(next.thumbnailRevision(2))
        try Data(contentsOf: previews.url(vault, other)).write(to: path)
        #expect(await next.savedThumbnail(1, revision: revision) == nil)
        next.clearThumbnails()
        try await browse(next, id: 1)
        #expect(await next.savedThumbnail(1, revision: revision) != nil)
        try await next.moveToTrash([1])
        #expect(FileManager.default.fileExists(atPath: path.path))
        try await next.deletePermanently([1])
        await next.saveThumbnail(decoded, id: 1, revision: revision)
        #expect(!FileManager.default.fileExists(atPath: path.path))
        #expect(FileManager.default.fileExists(atPath: previews.url(vault, other).path))
    }

    @Test func lowSpaceSkipsOptionalWorkAndOldPhotosRebuildOnlyWhenVisible() async throws {
        defer { cleanup() }
        let available = OSAllocatedUnfairLock<UInt64>(initialState: 0)
        var disk = previews
        disk.space = ImportSpace { _ in available.withLock { $0 } }
        let store = OfflineStore(root: install.root, service: install.service, previews: disk)
        let library = try await create(store)
        let url = try #require(Bundle.main.url(forResource: "fixture-1", withExtension: "png"))
        var image = try Data(contentsOf: url)
        image.append(Data(repeating: 0, count: 8 << 20))
        let stage = try MediaStaging(reservation: library.reserveImport())
        let info = MediaMetadata(name: "large.png", typeIdentifier: "public.png")
        try await library.importMedia([stage.copy(.legacy(image), metadata: info),
                                       stage.copy(.legacy(image), metadata: info)], to: nil)
        await library.thumbnailWork?.value
        store.lock()
        available.withLock { $0 = 100 << 20 }
        let next = try SampleLibrary(store: store, opened: await store.unlock(pattern: pattern))
        #expect(!FileManager.default.fileExists(atPath: disk.root.path))
        try await browse(next, id: 13)
        let first = try #require(next.thumbnailRevision(13))
        let second = try #require(next.thumbnailRevision(14))
        #expect(await next.savedThumbnail(13, revision: first) != nil)
        #expect(await next.savedThumbnail(14, revision: second) == nil)
    }

    @Test func authenticationBindsVaultAndItem() throws {
        let resource = try StreamResource(length: 123)
        let id = UUID()
        let bytes = try resource.sealThumbnail(Data([42]), vault: id, id: 13)
        #expect(throws: (any Error).self) { try resource.openThumbnail(bytes, vault: UUID(), id: 13) }
        #expect(throws: (any Error).self) { try resource.openThumbnail(bytes, vault: id, id: 14) }
    }
}
