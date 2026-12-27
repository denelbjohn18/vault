import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Only encrypted, disposable previews live here. Nothing in a catalog or backup depends on them.
struct ThumbnailFiles: Sendable {
    let root: URL
    var space: ImportSpace = ImportSpace { directory in
        guard let bytes = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityKey])
            .volumeAvailableCapacity, bytes > 0 else { return nil }
        return UInt64(bytes)
    }

    static let device = Self(root: URL.cachesDirectory.appending(path: "VaultPreviews"))
    private static let limit = 512 * 1024

    var canWrite: Bool {
        // Leave room for the next catalog replacement and avoid reclaiming space for a cache.
        (space.available(root.deletingLastPathComponent()) ?? 0) >= 32 << 20
    }

    func url(_ vault: UUID, _ revision: UUID) -> URL {
        root.appending(path: vault.uuidString).appending(path: revision.uuidString)
    }

    func remove(_ vault: UUID, _ revision: UUID) {
        _ = unlink(url(vault, revision).path)
    }

    func read(_ vault: UUID, id: Int, object: StreamResource) throws -> Data {
        let fd = open(url(vault, object.revision).path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else { throw StoreError.unavailable }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: Self.limit + 1), data.count <= Self.limit else {
            throw StoreError.corrupt
        }
        return try object.openThumbnail(data, vault: vault, id: id)
    }

    func write(_ bytes: Data, vault: UUID, id: Int, object: StreamResource) throws {
        guard bytes.count <= Self.limit - 60, canWrite else { return }
        let file = url(vault, object.revision)
        var directory = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        let encrypted = try object.sealThumbnail(bytes, vault: vault, id: id)
        try encrypted.write(to: file, options: [.atomic, .completeFileProtection])
    }

    static func encode(_ image: CGImage) -> Data? {
        let output = NSMutableData()
        let opaque = [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        let format: UTType = opaque ? .jpeg : .png
        guard let dest = CGImageDestinationCreateWithData(output, format.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.84] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? output as Data : nil
    }

    static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int, (1...320).contains(width),
              let height = info[kCGImagePropertyPixelHeight] as? Int, (1...320).contains(height)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}
