import CoreGraphics
import Foundation
import Observation

struct LibraryCatalog: Codable, Equatable {
    static let itemLimit = 10_000
    static let resourceLimit = itemLimit * 2  // A Live Photo has two encrypted originals.
    static let catalogLimit = 16 * 1024 * 1024
    static let folderLimit = 256
    static let folderNameLimit = 1024
    var samples: [Int] = []
    var favorites: Set<Int> = []
    var folders: [String: [Int]] = [:]
    var hideFilenames = false
    var hideCovers: Bool?  // Older catalogs show folder covers.
    var backupPreview = false
    var media: [Int: MediaMetadata]?  // Absent from existing sample catalogs.

    // Old folder titles may contain slashes. Only explicit parent links create a hierarchy.
    var folderParents: [String: String]?

    // Membership, ordering and favorites survive until the user permanently deletes an item.
    var trash: Set<Int>?

    var activeItems: [Int] {
        guard let trash, !trash.isEmpty else { return samples }
        return samples.filter { !trash.contains($0) }
    }

    func resources(for items: Set<Int>) -> Set<Int> {
        items.union(items.compactMap { media?[$0]?.motionID })
    }

    mutating func purge(_ items: Set<Int>) throws -> Set<Int> {
        guard !items.isEmpty, items.isSubset(of: trash ?? []) else { throw StoreError.corrupt }
        let removed = resources(for: items)
        samples.removeAll(where: items.contains)
        favorites.subtract(items)
        folders = folders.mapValues { $0.filter { !items.contains($0) } }
        for id in removed { media?.removeValue(forKey: id) }
        if media?.isEmpty == true { media = nil }
        trash?.subtract(items)
        if trash?.isEmpty == true { trash = nil }
        return removed
    }

    func children(of parent: String?) -> [String] {
        folders.keys.filter { folderParents?[$0] == parent }.sorted()
    }

    // A combining mark can join a slash into a single Swift Character.
    static func parentPath(_ path: String) -> String? {
        let scalars = path.unicodeScalars
        guard let slash = scalars.lastIndex(of: "/") else { return nil }
        return String(scalars[..<slash])
    }

    func validate(resourceIDs: Set<Int>) throws {
        let ids = Set(samples)
        let imported = media ?? [:]
        guard resourceIDs.count <= Self.resourceLimit, samples.count <= Self.itemLimit,
              imported.count <= Self.resourceLimit
        else { throw StoreError.tooLarge }
        for (child, parent) in folderParents ?? [:] {
            guard folders[child] != nil, folders[parent] != nil, Self.parentPath(child) == parent,
                  child.unicodeScalars.last != "/"
            else { throw StoreError.corrupt }
        }
        var motions = Set<Int>()
        for (still, info) in imported {
            guard let motion = info.motionID else { continue }
            guard ids.contains(still), info.isImage, !ids.contains(motion),
                  imported[motion]?.isVideo == true, motions.insert(motion).inserted
            else { throw StoreError.corrupt }
        }
        let filed = folders.values.flatMap { $0 }
        guard ids.count == samples.count, (trash ?? []).isSubset(of: ids), ids.union(motions) == resourceIDs,
              resourceIDs.allSatisfy({ (1...Self.resourceLimit + 12).contains($0) }),
              Set(imported.keys) == resourceIDs.filter({ $0 > 12 }), imported.values.allSatisfy(\.valid),
              favorites.isSubset(of: ids), Set(filed).isSubset(of: ids),
              Set(filed).count == filed.count, !folders.keys.contains("")
        else { throw StoreError.corrupt }
    }
}

@MainActor @Observable
final class SampleLibrary {
    private let store: OfflineStore
    private let handle: VaultHandle
    let isRescue: Bool
    let fromArchive: Bool
    private var thumbnails: NSCache<NSUUID, CGImage>? { store.thumbnails(for: handle)?.images }
    private(set) var catalog: LibraryCatalog
    private(set) var lengths: [Int: UInt64]
    private(set) var unavailable: Set<Int> = []
    private(set) var saving = false
    private(set) var needsBackup: Bool
    private(set) var writeFailed = false

    var samples: [Int] { catalog.activeItems }
    var trash: Set<Int> { catalog.trash ?? [] }
    var remainingCapacity: Int { max(0, LibraryCatalog.itemLimit - catalog.samples.count) }

    func size(of items: Set<Int>) -> UInt64 {
        catalog.resources(for: items).reduce(0) { $0 + (lengths[$1] ?? 0) }
    }

    var media: [Int: MediaMetadata] { catalog.media ?? [:] }
    var folders: [String: [Int]] { catalog.folders }
    var favorites: Set<Int> { catalog.favorites.subtracting(trash) }
    var hideFilenames: Bool { catalog.hideFilenames || !isUnlocked }

    init(store: OfflineStore, opened: OpenedVault) throws {
        self.store = store
        handle = opened.handle
        isRescue = opened.isRescue
        fromArchive = store.isArchive(opened.handle)
        needsBackup = store.needsBackup(opened.handle)
        catalog = try PropertyListDecoder().decode(LibraryCatalog.self, from: opened.catalog)
        lengths = opened.lengths
        try catalog.validate(resourceIDs: Set(lengths.keys))
    }

    var isUnlocked: Bool { store.isCurrent(handle) }

    func thumbnailRevision(_ id: Int) -> UUID? {
        guard lengths[id] != nil, !unavailable.contains(id) else { return nil }
        return store.revision(handle: handle, id: id)
    }

    func cachedThumbnail(_ id: Int, revision: UUID) throws -> CGImage? {
        try Task.checkCancellation()
        guard thumbnailRevision(id) == revision, let thumbnails else { throw StoreError.unavailable }
        return thumbnails.object(forKey: revision as NSUUID)
    }

    func cacheThumbnail(_ image: CGImage, id: Int, revision: UUID) throws {
        try Task.checkCancellation()
        guard thumbnailRevision(id) == revision, let thumbnails else { throw StoreError.unavailable }
        thumbnails.setObject(image, forKey: revision as NSUUID, cost: image.bytesPerRow * image.height)
    }

    @ObservationIgnored private(set) var thumbnailWork: Task<Void, Never>?

    func savedThumbnail(_ id: Int, revision: UUID) async -> Data? {
        guard thumbnailRevision(id) == revision else { return nil }
        return await store.savedThumbnail(handle: handle, id: id, revision: revision)
    }

    func saveThumbnail(_ bytes: Data, id: Int, revision: UUID) async {
        guard thumbnailRevision(id) == revision else { return }
        await store.saveThumbnail(bytes, handle: handle, id: id, revision: revision)
    }

    private func prepareThumbnails(_ photos: [(Int, UUID)]) {
        guard !photos.isEmpty else { return }
        let previous = thumbnailWork
        thumbnailWork = Task(priority: .utility) { [weak self] in
            await previous?.value
            for (id, revision) in photos {
                guard let self, isUnlocked, !Task.isCancelled else { return }
                guard let length = lengths[id], length > 0, length <= 24 << 20,
                      thumbnailRevision(id) == revision else { continue }
                guard await store.canSaveThumbnails(handle: handle) else { return }
                _ = try? await PreviewDecoder.shared.preview(library: self, id: id, length: length,
                                                            viewing: false, pdf: false, preparing: true)
            }
        }
    }

    func clearThumbnails() {
        thumbnails?.removeAllObjects()
    }

    func makeBackup(words: String) async throws -> BackupFile {
        guard !saving, isUnlocked else { throw StoreError.locked }
        let file = try await store.encryptedBackup(handle: handle, id: UUID(), words: words)
        guard isUnlocked else { throw StoreError.locked }
        return file
    }

    func copyFromArchive(_ selection: Set<Int>, words: String) async throws -> BackupFile {
        guard fromArchive, isUnlocked else { throw StoreError.locked }
        return try await store.copyFromArchive(handle: handle, selection: selection, words: words)
    }

    func read(_ id: Int, range: Range<UInt64>) async throws -> Data {
        guard isUnlocked else { throw StoreError.locked }
        let bytes = try await store.read(handle: handle, id: id, range: range)
        guard isUnlocked, !Task.isCancelled else { throw StoreError.locked }
        return bytes
    }

    func clear() {
        thumbnailWork?.cancel()
        thumbnailWork = nil
        clearThumbnails()
        lengths = [:]
        unavailable = []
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
        guard ids.count <= remainingCapacity else { throw StoreError.tooLarge }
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

    func reserveImport() throws -> ImportReservation {
        try ImportReservation(store: store, handle: handle, used: Set(media.keys))
    }

    func importMedia(_ sources: [MediaSource], to folder: String?) async throws {
        guard !sources.isEmpty, folder.map({ folders[$0] != nil }) ?? true else { throw StoreError.corrupt }
        try await save(sources, in: Array(repeating: folder, count: sources.count), catalog: catalog)
    }

    func importFolder(_ tree: FolderImport, to folder: String?) async throws {
        let paths = try tree.destinations(in: Set(folders.keys), under: folder)
        var next = catalog
        var parents = catalog.folderParents ?? [:]
        for path in tree.paths {
            guard let key = paths[path] else { throw StoreError.corrupt }
            next.folders[key] = []
            if let parentPath = LibraryCatalog.parentPath(path) {
                guard let parent = paths[parentPath] else { throw StoreError.corrupt }
                parents[key] = parent
            } else if let folder {
                parents[key] = folder
            }
        }
        if !parents.isEmpty { next.folderParents = parents }
        let destinations = tree.parents.compactMap { paths[$0] }
        guard destinations.count == tree.files.count else { throw StoreError.corrupt }
        try await save(tree.files, in: destinations, catalog: next)
    }

    private func save(_ sources: [MediaSource], in destinations: [String?], catalog: LibraryCatalog) async throws {
        guard sources.count <= remainingCapacity
        else { throw StoreError.tooLarge }
        var next = catalog
        var metadata = media
        var staged: [Int: MediaSource] = [:]
        func stage(_ source: MediaSource) throws -> Int {
            let id = source.reservedID
            guard id > 12, metadata[id] == nil else { throw StoreError.corrupt }
            metadata[id] = source.metadata
            staged[id] = source
            return id
        }
        for (source, folder) in zip(sources, destinations) {
            let primary = try stage(source)
            if let motion = source.motion {
                let video = try stage(motion)
                metadata[primary]?.motionID = video
            }
            next.samples.append(primary)
            if let folder { next.folders[folder]?.append(primary) }
        }
        if !metadata.isEmpty { next.media = metadata }
        try await commit(next, staged: staged)
    }

    func checkOriginals() async throws {
        guard !saving, isUnlocked else { throw StoreError.locked }
        saving = true
        defer { saving = false }
        let damaged = try await store.checkOriginals(handle: handle)
        guard isUnlocked, !Task.isCancelled else { throw StoreError.locked }
        for id in damaged {
            if let revision = thumbnailRevision(id) { thumbnails?.removeObject(forKey: revision as NSUUID) }
        }
        unavailable = damaged
    }

    func hasUnavailablePart(_ id: Int) -> Bool {
        unavailable.contains(id) || media[id]?.motionID.map(unavailable.contains) == true
    }

    func survivingPart(of id: Int) -> Int? {
        guard !trash.contains(id) else { return nil }
        return intactLivePhotoPart(of: id)
    }

    // Trash can describe a remaining part, but only restored items can be shared.
    func intactLivePhotoPart(of id: Int) -> Int? {
        guard let motion = media[id]?.motionID, isUnlocked,
              unavailable.contains(id) != unavailable.contains(motion) else { return nil }
        return unavailable.contains(id) ? motion : id
    }

    func moveToTrash(_ items: Set<Int>) async throws {
        guard !items.isEmpty, items.isSubset(of: Set(samples)) else { throw StoreError.corrupt }
        var next = catalog
        next.trash = trash.union(items)
        try await commit(next)
    }

    func restore(_ items: Set<Int>) async throws {
        guard !items.isEmpty, items.isSubset(of: trash) else { throw StoreError.corrupt }
        var next = catalog
        let remaining = trash.subtracting(items)
        next.trash = remaining.isEmpty ? nil : remaining
        try await commit(next)
    }

    func deletePermanently(_ items: Set<Int>) async throws {
        guard !saving, isUnlocked else { throw StoreError.locked }
        saving = true
        defer { saving = false }
        let revisions = items.compactMap(thumbnailRevision)
        let saved = try await store.purge(handle: handle, items: items)
        guard isUnlocked else { throw StoreError.locked }
        for revision in revisions { thumbnails?.removeObject(forKey: revision as NSUUID) }
        catalog = try PropertyListDecoder().decode(LibraryCatalog.self, from: saved.catalog)
        needsBackup = store.needsBackup(handle)
        lengths = saved.lengths
        unavailable.formIntersection(lengths.keys)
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
        needsBackup = store.needsBackup(handle)
        lengths = saved
        catalog = next
        if !staged.isEmpty || !adding.isEmpty {
            var imageTypes: [String: Bool] = [:]
            var photos: [(Int, UUID)] = []
            for id in next.samples.suffix(adding.count + staged.count) {
                if let source = staged[id] {
                    if imageTypes[source.typeIdentifier] == nil {
                        imageTypes[source.typeIdentifier] = source.metadata.isImage
                    }
                    guard imageTypes[source.typeIdentifier] == true else { continue }
                } else if adding[id] == nil { continue }
                if let revision = thumbnailRevision(id) { photos.append((id, revision)) }
            }
            prepareThumbnails(photos)
        }
    }
}

// Only the unlocked store owns this instance. Views never retain it between requests.
@MainActor
final class ThumbnailCache {
    nonisolated init() {}

    fileprivate private(set) lazy var images: NSCache<NSUUID, CGImage> = {
        let cache = NSCache<NSUUID, CGImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        cache.countLimit = 100
        return cache
    }()
}

extension FolderImport {
    // Resolve the whole tree before review. A repeated import gets a separate root.
    func destinations(in existing: Set<String>, under parent: String?) throws -> [String: String] {
        guard let root = paths.first, !root.isEmpty, !root.unicodeScalars.contains("/"),
              parent.map(existing.contains) ?? true, parents.count == files.count,
              Set(paths).count == paths.count,
              paths.dropFirst().allSatisfy({ $0.utf8.starts(with: (root + "/").utf8) }) else { throw StoreError.corrupt }
        guard existing.count + paths.count <= LibraryCatalog.folderLimit else { throw StoreError.tooLarge }
        let taken = Set(existing.map { $0.lowercased() })
        let prefix = parent.map { $0 + "/" } ?? ""
        for number in 1...(existing.count + 1) {
            let base = prefix + root + (number == 1 ? "" : " (\(number))")
            var result: [String: String] = [:]
            for path in paths {
                let key = base + path.dropFirst(root.count)
                guard key.utf8.count <= LibraryCatalog.folderNameLimit else { throw StoreError.tooLarge }
                if taken.contains(key.lowercased()) { break }
                result[path] = key
            }
            if result.count == paths.count { return result }
        }
        throw StoreError.corrupt
    }
}
