import Foundation
import Observation

struct LibraryCatalog: Codable, Equatable {
    var samples: [Int] = []
    var favorites: Set<Int> = []
    var folders: [String: [Int]] = [:]
    var hideFilenames = false
    var backupPreview = false

    func validate(resourceIDs: Set<Int>) throws {
        let ids = Set(samples)
        let filed = folders.values.flatMap { $0 }
        guard ids.count == samples.count, ids == resourceIDs,
              ids.allSatisfy({ (1...12).contains($0) }),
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
        let id = UUID()
        let ciphertext = try await store.encryptedBackup(handle: handle, id: id, words: words)
        guard isUnlocked else { throw StoreError.locked }
        return BackupFile(id: id, ciphertext: ciphertext)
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

    private func commit(_ next: LibraryCatalog, adding: [Int: URL] = [:]) async throws {
        guard !saving, store.isCurrent(handle) else { throw StoreError.locked }
        saving = true
        defer { saving = false }
        try next.validate(resourceIDs: Set(lengths.keys).union(adding.keys))
        let bytes = try PropertyListEncoder().encode(next)
        let saved = try await store.save(handle: handle, catalog: bytes, adding: adding)
        guard store.isCurrent(handle) else { throw StoreError.locked }
        lengths = saved
        catalog = next
    }
}
