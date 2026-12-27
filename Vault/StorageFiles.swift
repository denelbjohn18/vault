import Darwin
import Foundation

struct StorageFiles {
    let root: URL

    func slot(_ vault: UUID) -> URL { root.appending(path: vault.uuidString) }
    func mirror(_ vault: UUID) -> URL { slot(vault).appendingPathExtension("mirror") }
    func receipt(_ vault: UUID) -> URL { slot(vault).appendingPathExtension("receipt") }

    // Rescue never runs staging cleanup, enrolls keys or changes a published file.
    func rescueIDs() throws -> Set<UUID> {
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
        return Set(names.compactMap { Self.uuid($0, suffix: "") ?? Self.uuid($0, suffix: ".mirror") })
    }

    private func directory(_ vault: UUID) -> URL { root.appending(path: vault.uuidString + ".objects") }
    func object(_ vault: UUID, _ revision: UUID) -> URL {
        directory(vault).appending(path: revision.uuidString)
    }

    private func marker(_ vault: UUID, _ revision: UUID) -> URL {
        directory(vault).appending(path: revision.uuidString + ".pending")
    }

    private func protect(_ path: URL) throws {
        var url = path
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    private func prepare(_ directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        let values = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else { throw StoreError.corrupt }
        try protect(directory)
    }

    // Other instances must never interpret live staging as a crashed writer.
    func exclusive<T>(_ work: () throws -> T) throws -> T {
        try prepare(root)
        let fd = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { throw StoreError.unavailable }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw StoreError.unavailable }
        defer { flock(fd, LOCK_UN) }
        return try work()
    }

    func ids(allowDamagedSiblings: Bool = false) throws -> [UUID] {
        var vaults: [UUID] = []
        var objectFolders = Set<UUID>()
        var restores = Set<UUID>()
        var copies = Set<UUID>()
        for name in try FileManager.default.contentsOfDirectory(atPath: root.path) {
            if let id = Self.uuid(name, suffix: ".mirror") ?? Self.uuid(name, suffix: ".receipt") {
                copies.insert(id)
                continue
            }
            if let id = Self.uuid(name, suffix: ".restoring") {
                restores.insert(id)
                continue
            }
            if let id = Self.uuid(name, suffix: ".objects") {
                objectFolders.insert(id)
                continue
            }
            if Self.uuid(name, suffix: ".stage") != nil {
                // A stage is never the commit point, including the older single-file format.
                try removeFile(root.appending(path: name))
                continue
            }
            guard let id = Self.uuid(name, suffix: "") else { throw StoreError.corrupt }
            vaults.append(id)
        }
        // A companion with no primary is evidence of damage, never a fresh installation.
        if (!allowDamagedSiblings || vaults.isEmpty) && !copies.isSubset(of: vaults) {
            throw StoreError.corrupt
        }
        for id in restores {
            if copies.contains(id) && !vaults.contains(id) { continue }
            if !vaults.contains(id), objectFolders.contains(id) {
                // The slot never published. Remove only pending objects from this new restore.
                do {
                    try reconcile(id, references: [])
                    guard rmdir(directory(id).path) == 0 || errno == ENOENT else { throw StoreError.corrupt }
                    objectFolders.remove(id)
                } catch where allowDamagedSiblings && !vaults.isEmpty {
                    // Preserve an unresolved restore. Healthy siblings remain available for pattern unlock.
                    continue
                }
            }
            try endRestore(id)
        }
        // Missing metadata must never turn remaining ciphertext into an apparently fresh install.
        if (!allowDamagedSiblings || vaults.isEmpty) && !objectFolders.isSubset(of: vaults) {
            throw StoreError.corrupt
        }
        return vaults
    }

    private static func uuid(_ name: String, suffix: String) -> UUID? {
        guard name.hasSuffix(suffix), let id = UUID(uuidString: String(name.dropLast(suffix.count))),
              name == id.uuidString + suffix else { return nil }
        return id
    }

    private func removeFile(_ url: URL) throws {
        // Never recurse into a directory or follow a link during cleanup.
        guard unlink(url.path) == 0 || errno == ENOENT else { throw StoreError.unavailable }
    }

    struct PreparedMirror: Sendable {
        let copy: URL
        let receipt: URL

        func discard() {
            _ = unlink(copy.path)
            _ = unlink(receipt.path)
        }
    }

    // Separate writes (not links or clones). Check the copy against the already
    // authenticated bytes. A receipt distinguishes a current copy from an old one.
    func prepareMirror(_ bytes: Data) throws -> PreparedMirror {
        let copy = try newStage(bytes)
        do {
            let stamp = Data(bytes.suffix(32))
            let receipt = try newStage(stamp)
            let pair = PreparedMirror(copy: copy, receipt: receipt)
            guard try Data(contentsOf: copy) == bytes, try Data(contentsOf: receipt) == stamp else {
                pair.discard()
                throw StoreError.corrupt
            }
            return pair
        } catch {
            _ = unlink(copy.path)
            throw error
        }
    }

    func currentDigest(_ id: UUID) throws -> Data? {
        let path = receipt(id)
        let fd = open(path.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        if fd < 0 && errno == ENOENT { return nil }
        guard fd >= 0 else { throw StoreError.unavailable }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        guard let value = try file.read(upToCount: 33), value.count == 32 else { return nil }
        return value
    }

    func retireMirror(_ id: UUID) throws {
        try removeFile(mirror(id))
        try removeFile(receipt(id))
    }

    // Only a committed primary can acquire a receipt. If interrupted, the next
    // authenticated unlock can recreate the pair from that primary.
    func installMirror(_ pair: PreparedMirror, for id: UUID) throws {
        guard rename(pair.copy.path, mirror(id).path) == 0,
              rename(pair.receipt.path, receipt(id).path) == 0 else { throw StoreError.unavailable }
    }

    func beginRestore(_ id: UUID) throws {
        guard !FileManager.default.fileExists(atPath: slot(id).path),
              !FileManager.default.fileExists(atPath: directory(id).path) else { throw StoreError.corrupt }
        try write(Data(), to: root.appending(path: id.uuidString + ".restoring"))
    }

    func endRestore(_ id: UUID) throws {
        try removeFile(root.appending(path: id.uuidString + ".restoring"))
    }

    func newStage(_ bytes: Data) throws -> URL {
        let url = root.appending(path: UUID().uuidString + ".stage")
        try write(bytes, to: url)
        return url
    }

    private func write(_ bytes: Data, to url: URL) throws {
        try bytes.write(to: url, options: [.completeFileProtection, .withoutOverwriting])
        try protect(url)
        let output = try FileHandle(forWritingTo: url)
        defer { try? output.close() }
        try output.synchronize()
    }

    func stage(vault: UUID, id: Int, input: ResourceInput,
               check: () throws -> Void) throws -> StreamResource {
        try prepare(directory(vault))
        return try StreamResource(vault: vault, id: id, source: input, destination: { revision, _ in
            let dest = object(vault, revision)
            guard !FileManager.default.fileExists(atPath: dest.path) else { throw StoreError.corrupt }
            try write(Data(), to: marker(vault, revision))
            try Data().write(to: dest, options: [.completeFileProtection, .withoutOverwriting])
            try protect(dest)
            return dest
        }, check: check)
    }

    // Link the same protected file into the pending set. The review name stays valid
    // through a failed commit, even if reconciliation removes the pending name on retry.
    func adopt(_ source: MediaSource, vault: UUID, id: Int, check: () throws -> Void) throws {
        try prepare(directory(vault))
        let revision = source.object.revision
        let destination = object(vault, revision)
        let info = try source.stagedURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .linkCountKey])
        guard info.isRegularFile == true, info.isSymbolicLink == false, info.linkCount == 1,
              !FileManager.default.fileExists(atPath: destination.path)
        else { throw StoreError.corrupt }
        try check()
        let pending = marker(vault, revision)
        try write(Data(), to: pending)
        guard link(source.stagedURL.path, destination.path) == 0 else {
            try removeFile(pending)
            throw StoreError.unavailable
        }
        try protect(destination)
        try source.object.verify(at: destination, vault: vault, id: id, check: check)
    }

    // Before committing a purge, mark each old revision just like a staged import.
    // A crash on either side of the rename leaves the published slot in charge.
    func markForRemoval(_ vault: UUID, revisions: Set<UUID>, check: () throws -> Void) throws {
        try prepare(directory(vault))
        for revision in revisions {
            try check()
            try write(Data(), to: marker(vault, revision))
        }
    }

    /// Only the authenticated, published catalog decides ownership. Unmarked objects stay untouched.
    func reconcile(_ vault: UUID, references: Set<UUID>) throws {
        let folder = directory(vault)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try prepare(folder)
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
            guard let revision = Self.uuid(name, suffix: ".pending") else { continue }
            if !references.contains(revision) { try removeFile(object(vault, revision)) }
            try removeFile(marker(vault, revision))
        }
    }
}
