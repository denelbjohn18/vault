import Foundation
import Observation

struct LibraryCatalog: Codable, Equatable {
    static let itemLimit = 128
    static let folderLimit = 256
    static let folderNameLimit = 1024
    var samples: [Int] = []
    var favorites: Set<Int> = []
    var folders: [String: [Int]] = [:]
    var hideFilenames = false
    var backupPreview = false
    var media: [Int: MediaMetadata]?  // Absent from existing sample catalogs.

    func validate(resourceIDs: Set<Int>) throws {
        let ids = Set(samples)
        let imported = media ?? [:]
        guard samples.count <= Self.itemLimit, imported.count <= Self.itemLimit
        else { throw StoreError.tooLarge }
        let filed = folders.values.flatMap { $0 }
        guard ids.count == samples.count, ids == resourceIDs,
              ids.allSatisfy({ (1...Self.itemLimit + 12).contains($0) }),
              Set(imported.keys) == ids.filter({ $0 > 12 }), imported.values.allSatisfy(\.valid),
              favorites.isSubset(of: ids), Set(filed).isSubset(of: ids),
              Set(filed).count == filed.count, !folders.keys.contains("")
        else { throw StoreError.corrupt }
    }
}

@MainActor @Observable
final class SampleLibrary {
    private let store: OfflineStore
    private let handle: VaultHandle
    private(set) var catalog: LibraryCatalog
    private(set) var lengths: [Int: UInt64]
    private(set) var saving = false
    private(set) var writeFailed = false

    var samples: [Int] { catalog.samples }
    var media: [Int: MediaMetadata] { catalog.media ?? [:] }
    var folders: [String: [Int]] { catalog.folders }
    var favorites: Set<Int> { catalog.favorites }
    var hideFilenames: Bool { catalog.hideFilenames }

    init(store: OfflineStore, opened: OpenedVault) throws {
        self.store = store
        handle = opened.handle
        catalog = try PropertyListDecoder().decode(LibraryCatalog.self, from: opened.catalog)
        lengths = opened.lengths
        try catalog.validate(resourceIDs: Set(lengths.keys))
    }

    var isUnlocked: Bool { store.isCurrent(handle) }

    func makeBackup(words: String) async throws -> BackupFile {
        guard !saving, isUnlocked else { throw StoreError.locked }
        let file = try await store.encryptedBackup(handle: handle, id: UUID(), words: words)
        guard isUnlocked else { throw StoreError.locked }
        return file
    }

    func read(_ id: Int, range: Range<UInt64>) async throws -> Data {
        guard isUnlocked else { throw StoreError.locked }
        let bytes = try await store.read(handle: handle, id: id, range: range)
        guard isUnlocked, !Task.isCancelled else { throw StoreError.locked }
        return bytes
    }

    func clear() {
        lengths = [:]
        catalog = LibraryCatalog()
    }

    // Only the bundled PNG fixtures are materialized. Larger media must use the range reader.
    func original(_ id: Int) async throws -> Data {
        guard let length = lengths[id], length <= UInt64(StreamResource.chunkSize),
              store.isCurrent(handle) else { throw StoreError.unavailable }
        let data = try await store.read(handle: handle, id: id, range: 0..<length)
        guard store.isCurrent(handle) else { throw StoreError.locked }
        guard data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]) else { throw StoreError.corrupt }
        return data
    }

    func add(_ ids: [Int], to folder: String?) async throws {
        var newCatalog = catalog
        var sources: [Int: URL] = [:]
        guard folder.map({ folders[$0] != nil }) ?? true, !ids.isEmpty else { throw StoreError.corrupt }
        for id in ids {
            guard (1...12).contains(id), lengths[id] == nil, sources[id] == nil,
                  let url = Bundle.main.url(forResource: "fixture-\(id)", withExtension: "png")
            else { throw StoreError.corrupt }
            sources[id] = url
            newCatalog.samples.append(id)
            if let folder { newCatalog.folders[folder]?.append(id) }
        }
        try await commit(newCatalog, adding: sources)
    }

    func importMedia(_ sources: [MediaSource], to folder: String?) async throws {
        guard !sources.isEmpty, folder.map({ folders[$0] != nil }) ?? true else { throw StoreError.corrupt }
        guard samples.count + sources.count <= LibraryCatalog.itemLimit else { throw StoreError.tooLarge }
        var next = catalog
        var metadata = media
        var staged: [Int: MediaSource] = [:]
        var id = 13
        for source in sources {
            while metadata[id] != nil { id += 1 }
            metadata[id] = source.metadata
            staged[id] = source
            next.samples.append(id)
            if let folder { next.folders[folder]?.append(id) }
        }
        next.media = metadata
        try await commit(next, staged: staged)
    }

    @discardableResult
    func change(_ modify: (inout LibraryCatalog) -> Void) async -> Bool {
        guard !saving else { return false }
        var next = catalog
        modify(&next)
        do {
            try await commit(next)
            return true
        } catch {
            if store.isCurrent(handle) { writeFailed = true }
            return false
        }
    }

    private func commit(_ next: LibraryCatalog, adding: [Int: URL] = [:], staged: [Int: MediaSource] = [:]) async throws {
        guard !saving, store.isCurrent(handle) else { throw StoreError.locked }
        saving = true
        defer { saving = false }
        try next.validate(resourceIDs: Set(lengths.keys).union(adding.keys).union(staged.keys))
        let bytes = try PropertyListEncoder().encode(next)
        let saved = try await store.save(handle: handle, catalog: bytes, adding: adding, staged: staged)
        guard store.isCurrent(handle) else { throw StoreError.locked }
        lengths = saved
        catalog = next
    }
}
