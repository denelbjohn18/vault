import Foundation

struct InsufficientImportSpace: LocalizedError {
    var errorDescription: String? { "Not enough space on this device. Free up space and try again." }
}

struct ImportSpace: Sendable {
    let available: @Sendable (URL) -> UInt64?

    static let device = Self { directory in
        // Use a fresh URL so a retry doesn't reuse a cached capacity value.
        let url = URL(fileURLWithPath: directory.path, isDirectory: true)
        if let bytes = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage, bytes >= 0 { return UInt64(bytes) }
        guard let bytes = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey])
            .volumeAvailableCapacity, bytes >= 0 else { return nil }
        return UInt64(bytes)
    }

    // Estimates only. Writes and verification still have to succeed if free space changes
    // or the volume can't report capacity. Round each encrypted file up to a 4 KiB block.
    static func fileBytes(_ length: UInt64) throws -> UInt64 {
        guard length <= StreamResource.maxLength else { throw StoreError.tooLarge }
        let stored = StreamResource.storedLength(length)
        return (stored + 4095) / 4096 * 4096
    }

    // Allow for the replacement slot's envelope and the resource descriptors in its plist.
    static func slotBytes(catalogSize: Int, resources: Int) -> UInt64 {
        2 * (UInt64(catalogSize) + UInt64(resources) * 256) + 64 * 1024
    }
}
