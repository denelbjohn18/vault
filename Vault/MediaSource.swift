import Foundation
import os
import UniformTypeIdentifiers

struct MediaMetadata: Codable, Equatable, Sendable {
    let name: String
    let typeIdentifier: String
    var motionID: Int?

    var isImage: Bool { UTType(typeIdentifier)?.conforms(to: .image) == true }
    var isVideo: Bool { UTType(typeIdentifier)?.conforms(to: .movie) == true }

    // Names from Files and decoded backups can become export filenames.
    private static let forbiddenFilenameCharacters = CharacterSet.controlCharacters
        .union(CharacterSet(charactersIn: "/\\:"))

    var valid: Bool {
        !name.isEmpty && name != "." && name != ".." && name.utf8.count <= 255 &&
        name.rangeOfCharacter(from: Self.forbiddenFilenameCharacters) == nil &&
        !typeIdentifier.isEmpty && typeIdentifier.utf8.count <= 255 &&
        typeIdentifier.utf8.allSatisfy { $0.isASCIIIdentifierByte }
    }
}

private extension UInt8 {
    var isASCIIIdentifierByte: Bool {
        (65...90).contains(self) || (97...122).contains(self) || (48...57).contains(self) ||
        self == 45 || self == 46
    }
}

// Capture and approved export use short-lived protected files. Import review reads encrypted staging.
final class TransferFolder: Sendable {
    private static let root = URL.temporaryDirectory.appending(path: "VaultTransfers", directoryHint: .isDirectory)
    let url: URL

    init() throws {
        var folder = Self.root.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        url = folder
    }

    static func cleanAfterRelaunch() {
        // Only the app's own temporary directory, before creating any new transfer.
        try? FileManager.default.removeItem(at: root)
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}

final class MediaSource: Sendable {
    let motion: MediaSource?
    private let folder: TransferFolder
    private let owner: UUID
    private let object: StreamResource
    let metadata: MediaMetadata
    var name: String { metadata.name }
    var typeIdentifier: String { metadata.typeIdentifier }
    var length: UInt64 { object.length }

    fileprivate init(folder: TransferFolder, metadata: MediaMetadata, input: ResourceInput,
                     reserve: (UInt64) throws -> Void,
                     check: @Sendable () throws -> Void) throws {
        motion = nil
        self.folder = folder
        self.metadata = metadata
        let owner = UUID()
        self.owner = owner
        object = try StreamResource(vault: owner, id: 0, source: input, destination: { revision, length in
            try reserve(length)
            let target = folder.url.appending(path: revision.uuidString)
            try Data().write(to: target, options: [.completeFileProtection, .withoutOverwriting])
            return target
        }, check: check)
    }

    private init(still: MediaSource, motion: MediaSource) {
        folder = still.folder
        owner = still.owner
        object = still.object
        metadata = still.metadata
        self.motion = motion
    }

    func reviewLabels(index: Int, hideFilenames: Bool) -> (title: String, motion: String?) {
        let title = hideFilenames ? "Private item \(index + 1)" : name
        return (title, motion.map { hideFilenames ? "Live Photo" : "Live Photo · " + $0.name })
    }

    func paired(with video: MediaSource) throws -> MediaSource {
        guard motion == nil, video.motion == nil, metadata.isImage, video.metadata.isVideo,
              length > 0, video.length > 0 else { throw StoreError.corrupt }
        return MediaSource(still: self, motion: video)
    }

    @concurrent func readPreview(_ range: Range<UInt64>) async throws -> Data {
        try Task.checkCancellation()
        guard range.upperBound <= length, range.upperBound - range.lowerBound <= UInt64(StreamResource.chunkSize)
        else { throw StoreError.corrupt }
        return try read(offset: range.lowerBound, count: Int(range.upperBound - range.lowerBound))
    }

    func read(offset: UInt64, count: Int) throws -> Data {
        try object.read(from: folder.url.appending(path: object.revision.uuidString), vault: owner,
                        id: 0, range: offset..<(offset + UInt64(count))) { try Task.checkCancellation() }
    }
}

final class MediaStaging: Sendable {
    private let folder: TransferFolder
    private let remaining: OSAllocatedUnfairLock<UInt64?>

    // The review copy stays on disk until the vault copy is committed. Budget both
    // from one capacity reading per selection, including parts supplied by Photos later.
    init(space: ImportSpace? = .device, batchBytes: UInt64 = 0) throws {
        folder = try TransferFolder()
        var budget: UInt64?
        if let available = space?.available(folder.url) {
            let overhead = ImportSpace.slotBytes(catalogSize: 0, resources: 0)
            guard available >= overhead, (available - overhead) / 2 >= batchBytes
            else { throw InsufficientImportSpace() }
            budget = (available - overhead) / 2
        }
        remaining = OSAllocatedUnfairLock(initialState: budget)
    }

    private func reserve(_ length: UInt64) throws {
        let bytes = try ImportSpace.fileBytes(length)
        try remaining.withLock { budget in
            guard let available = budget else { return }
            guard available >= bytes else { throw InsufficientImportSpace() }
            budget = available - bytes
        }
    }

    @concurrent func copyFile(_ url: URL) async throws -> MediaSource {
        guard url.isFileURL else { throw StoreError.unavailable }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        nonisolated(unsafe) let coordinator = NSFileCoordinator()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            var error: NSError?
            var result: Result<MediaSource, Error>?
            coordinator.coordinate(readingItemAt: url, options: [], error: &error) { local in
                result = Result {
                    try copy(local, name: url.lastPathComponent, typeIdentifier: nil)
                }
            }
            try Task.checkCancellation()
            guard let result, error == nil else { throw StoreError.unavailable }
            return try result.get()
        } onCancel: { coordinator.cancel() }
    }

    // Photos already supplies a temporary local copy for the duration of its callback.
    func copy(_ url: URL, name: String?, typeIdentifier: String?,
              check: @Sendable () throws -> Void = { try Task.checkCancellation() }) throws -> MediaSource {
        try check()
        guard url.isFileURL else { throw StoreError.unavailable }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw StoreError.unavailable }
        var filename = name.flatMap { $0.isEmpty ? nil : $0 } ?? url.lastPathComponent
        let ext = url.pathExtension
        let suggested = (filename as NSString).pathExtension
        let delivered = ext.isEmpty ? nil : UTType(filenameExtension: ext)
        let declared = typeIdentifier.flatMap { UTType($0) }
        let named = suggested.isEmpty ? nil : UTType(filenameExtension: suggested)
        let type = [delivered, declared, named].compactMap { $0 }.first { !$0.isDynamic && $0 != .data } ?? .data
        if declared != nil, named != type, let suffix = type.preferredFilenameExtension {
            filename = (filename as NSString).deletingPathExtension + "." + suffix
        }
        let metadata = MediaMetadata(name: filename, typeIdentifier: type.identifier)
        let descriptor = url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return Int32(-1) }
            return open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        }
        guard descriptor >= 0 else { throw StoreError.unavailable }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        return try copy(.file(file), metadata: metadata, check: check)
    }

    func copy(_ input: ResourceInput, metadata: MediaMetadata,
              check: @Sendable () throws -> Void = { try Task.checkCancellation() }) throws -> MediaSource {
        guard metadata.valid, metadata.motionID == nil else { throw StoreError.unavailable }
        try check()
        return try MediaSource(folder: folder, metadata: metadata, input: input, reserve: reserve, check: check)
    }
}
