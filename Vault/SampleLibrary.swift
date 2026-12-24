import Foundation
import Observation

struct LibraryCatalog: Codable, Equatable {
    var samples: [Int] = []
    var favorites: Set<Int> = []
    var folders: [String: [Int]] = [:]
    var hideFilenames = false
    var backupPreview = false

    func validate(resources: [Int: Data]) throws {
        let ids = Set(samples)
        let filed = folders.values.flatMap { $0 }
        guard ids.count == samples.count, ids == Set(resources.keys),
              ids.allSatisfy({ (1...12).contains($0) }),
              favorites.isSubset(of: ids), Set(filed).isSubset(of: ids),
              Set(filed).count == filed.count, !folders.keys.contains(""),
              resources.values.allSatisfy({ $0.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]) })
        else { throw StoreError.corrupt }
    }
}

@MainActor @Observable
final class SampleLibrary {
    private let store: OfflineStore
    private let handle: VaultHandle
    private(set) var catalog: LibraryCatalog
    private(set) var originals: [Int: Data]
    private(set) var saving = false
    private(set) var writeFailed = false

    var samples: [Int] { catalog.samples }
    var folders: [String: [Int]] { catalog.folders }
    var favorites: Set<Int> { catalog.favorites }
    var hideFilenames: Bool { catalog.hideFilenames }
    var backupPreview: Bool { catalog.backupPreview }

    init(store: OfflineStore, opened: OpenedVault) throws {
        self.store = store
        handle = opened.handle
        catalog = try PropertyListDecoder().decode(LibraryCatalog.self, from: opened.catalog)
        originals = opened.resources
        try catalog.validate(resources: originals)
    }

    func clear() {
        originals = [:]
        catalog = LibraryCatalog()
    }

    func add(_ ids: [Int], to folder: String?) async throws {
        var newCatalog = catalog
        var resources = originals
        guard folder.map({ folders[$0] != nil }) ?? true, !ids.isEmpty else { throw StoreError.corrupt }
        for id in ids {
            guard (1...12).contains(id), resources[id] == nil,
                  let url = Bundle.main.url(forResource: "fixture-\(id)", withExtension: "png")
            else { throw StoreError.corrupt }
            resources[id] = try Data(contentsOf: url)
            newCatalog.samples.append(id)
            if let folder { newCatalog.folders[folder]?.append(id) }
        }
        try await commit(newCatalog, resources: resources)
    }

    @discardableResult
    func change(_ modify: (inout LibraryCatalog) -> Void) async -> Bool {
        guard !saving else { return false }
        var next = catalog
        modify(&next)
        do {
            try await commit(next, resources: originals)
            return true
        } catch {
            if store.isCurrent(handle) { writeFailed = true }
            return false
        }
    }

    private func commit(_ next: LibraryCatalog, resources: [Int: Data]) async throws {
        guard !saving, store.isCurrent(handle) else { throw StoreError.locked }
        saving = true
        defer { saving = false }
        try next.validate(resources: resources)
        let bytes = try PropertyListEncoder().encode(next)
        try await store.save(handle: handle, catalog: bytes, resources: resources)
        guard store.isCurrent(handle) else { throw StoreError.locked }
        originals = resources
        catalog = next
    }
}
