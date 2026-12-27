import Darwin
import Foundation

struct FolderImport: Sendable {
    let paths: [String]
    let files: [MediaSource]
    let parents: [String]

    private static let entryKeys: Set<URLResourceKey> = [.isPackageKey, .isAliasFileKey]

    @concurrent static func prepare(_ url: URL, limit: Int,
                                    reservation: ImportReservation? = nil, space: ImportSpace = .device,
                                    progress: @Sendable (Int, Int?) -> Void = { _, _ in }) async throws -> Self {
        try Task.checkCancellation()
        guard url.isFileURL else { throw StoreError.unavailable }
        guard limit >= 0 else { throw StoreError.tooLarge }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // Coordinating a read can itself fetch a placeholder.
        guard try inspect(url).st_mode & S_IFMT == S_IFDIR else { throw StoreError.unavailable }
        nonisolated(unsafe) let coordinator = NSFileCoordinator()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            var error: NSError?
            var result: Result<Self, Error>?
            coordinator.coordinate(readingItemAt: url, options: [], error: &error) { local in
                result = Result { try stage(local, limit: min(limit, LibraryCatalog.itemLimit),
                                            reservation: reservation, space: space, progress: progress) }
            }
            try Task.checkCancellation()
            guard let result, error == nil else { throw StoreError.unavailable }
            return try result.get()
        } onCancel: { coordinator.cancel() }
    }

    private static func inspect(_ url: URL, checkDownload: Bool = true) throws -> stat {
        try Task.checkCancellation()
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0,
              info.st_mode & S_IFMT == S_IFDIR || info.st_mode & S_IFMT == S_IFREG,
              !url.lastPathComponent.hasPrefix(".") || url.pathExtension.lowercased() != "icloud"
        else { throw StoreError.unavailable }
        let values = try url.resourceValues(forKeys: entryKeys)
        if checkDownload {
            let cloud = try url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
            guard cloud.ubiquitousItemDownloadingStatus != .notDownloaded else { throw StoreError.unavailable }
        }
        guard values.isPackage != true, values.isAliasFile != true,
              MediaMetadata(name: url.lastPathComponent, typeIdentifier: "public.data").valid
        else { throw StoreError.unavailable }
        return info
    }

    private static func stage(_ root: URL, limit: Int, reservation: ImportReservation?,
                              space: ImportSpace, progress: @Sendable (Int, Int?) -> Void) throws -> Self {
        let original = try inspect(root)
        // Same-volume descendants of a local folder still get the per-entry dataless,
        // placeholder, alias and link checks. Avoid a provider round trip for every local name.
        let checkDownload = try root.resourceValues(forKeys: [.isUbiquitousItemKey]).isUbiquitousItem != false
        var failed = false
        guard original.st_mode & S_IFMT == S_IFDIR,
              let entries = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(entryKeys),
                  errorHandler: { _, _ in failed = true; return false })
        else { throw StoreError.unavailable }

        var ancestors = [root.lastPathComponent]
        var observed = [(root, original)]
        var paths = Set(ancestors)
        var batchBytes: UInt64 = 0
        var inputs: [(parent: String, url: URL)] = []
        for entry in entries {
            try reservation?.check()
            let level = entries.level
            guard let url = entry as? URL, level > 0, level <= ancestors.count else { throw StoreError.unavailable }
            ancestors.removeSubrange(level...)
            let parent = ancestors[level - 1]
            let info = try inspect(url, checkDownload: checkDownload)
            // Foundation does not descend into mounted volumes.
            guard info.st_dev == original.st_dev else { throw StoreError.unavailable }
            observed.append((url, info))
            if info.st_mode & S_IFMT == S_IFDIR {
                let path = parent + "/" + url.lastPathComponent
                guard paths.count < LibraryCatalog.folderLimit, path.utf8.count <= LibraryCatalog.folderNameLimit
                else { throw StoreError.tooLarge }
                guard paths.insert(path).inserted else { throw StoreError.unavailable }
                ancestors.append(path)
            } else if url.lastPathComponent != ".DS_Store" {
                guard inputs.count < limit else { throw StoreError.tooLarge }
                batchBytes += try ImportSpace.fileBytes(UInt64(info.st_size))
                inputs.append((parent, url))
                if inputs.count.isMultiple(of: 100) { progress(inputs.count, nil) }
            }
        }
        guard !failed else { throw StoreError.unavailable }
        inputs.sort { ($0.parent, $0.url.lastPathComponent) < ($1.parent, $1.url.lastPathComponent) }
        let staging = try MediaStaging(reservation: reservation, space: space, batchBytes: batchBytes)
        progress(0, inputs.count)
        let files = try inputs.enumerated().map { index, input in
            let file = try staging.copy(input.url, name: nil, typeIdentifier: nil)
            if (index + 1).isMultiple(of: 100) || index + 1 == inputs.count { progress(index + 1, inputs.count) }
            return file
        }
        // A directory read claim cannot prevent every provider from changing descendants.
        for (url, before) in observed {
            try Task.checkCancellation()
            var after = stat()
            guard lstat(url.path, &after) == 0, after.st_dev == before.st_dev, after.st_ino == before.st_ino,
                  after.st_mtimespec.tv_sec == before.st_mtimespec.tv_sec,
                  after.st_mtimespec.tv_nsec == before.st_mtimespec.tv_nsec
            else { throw StoreError.unavailable }
        }
        return Self(paths: paths.sorted(), files: files, parents: inputs.map(\.parent))
    }
}
