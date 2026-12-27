import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let vaultBackup = UTType(exportedAs: "com.denelbjohn18.vault.backup", conformingTo: .data)
}

enum BackupError: Error, Equatable {
    case damaged, unavailable, tooLarge, wrongWords

    var explanation: String {
        switch self {
        case .damaged: "Vault couldn’t verify the backup. Choose another file."
        case .unavailable: "The backup is unavailable. Check file access and try again."
        case .tooLarge: "This backup exceeds the current format’s size limits."
        case .wrongWords: "Check all nine words and their order. If they’re correct, try another copy of the backup."
        }
    }
}

// A stable, protected local file keeps Files transfers and restore bounded in memory.
struct BackupFile: Transferable, Sendable {
    struct Source: Sendable {
        let name: String
        let byteCount: Int
    }

    let id: UUID
    let isLegacy: Bool
    let source: Source?
    private let folder: TransferFolder

    var url: URL { folder.url.appending(path: "Vault-\(id.uuidString.prefix(8)).vaultbackup") }

    init(id: UUID, isLegacy: Bool = false, source: Source? = nil) throws {
        self.id = id
        self.isLegacy = isLegacy
        self.source = source
        folder = try TransferFolder()
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .vaultBackup) { item in
            SentTransferredFile(item.url)
        }.suggestedFileName { $0.url.lastPathComponent }
    }

    @concurrent static func read(_ url: URL) async throws -> Self {
        nonisolated(unsafe) let coordinator = NSFileCoordinator()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            let file = try read(url, with: coordinator)
            try Task.checkCancellation()
            return file
        } onCancel: { coordinator.cancel() }
    }

    private static func read(_ url: URL, with coordinator: NSFileCoordinator) throws -> Self {
        guard url.isFileURL else { throw BackupError.damaged }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var error: NSError?
        var result: Result<Self, Error>?
        coordinator.coordinate(readingItemAt: url, options: [], error: &error) { local in
            result = Result { try stage(local, name: url.lastPathComponent) }
        }
        guard let result, error == nil else { throw BackupError.unavailable }
        return try result.get()
    }

    private static func stage(_ local: URL, name sourceName: String) throws -> Self {
        try Task.checkCancellation()
        let values = try local.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true,
              let length = values.fileSize, length >= 40 else { throw BackupError.damaged }
        let input = try FileHandle(forReadingFrom: local)
        defer { try? input.close() }
        guard let header = try input.read(upToCount: 40), header.count == 40,
              let name = String(data: header.prefix(36), encoding: .utf8),
              let id = UUID(uuidString: name), id.uuidString == name,
              header[36..<39] == Data("VBK".utf8), let version = header.last,
              (version == 1 && length == BackupArchive.fileSize + 36) || version == 2
        else { throw BackupError.damaged }
        let file = try Self(id: id, isLegacy: version == 1, source: Source(name: sourceName, byteCount: length))
        try header.write(to: file.url, options: [.completeFileProtection, .withoutOverwriting])
        let output = try FileHandle(forWritingTo: file.url)
        defer { try? output.close() }
        try output.seekToEnd()
        var remaining = length - header.count
        while remaining > 0 {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let bytes = try input.read(upToCount: min(remaining, StreamResource.chunkSize)),
                      !bytes.isEmpty else { throw BackupError.damaged }
                try output.write(contentsOf: bytes)
                remaining -= bytes.count
            }
        }
        if let extra = try input.read(upToCount: 1), !extra.isEmpty { throw BackupError.damaged }
        try output.close()
        return file
    }

    func legacyBytes() throws -> Data {
        guard isLegacy else { throw BackupError.damaged }
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        try input.seek(toOffset: 36)
        guard let bytes = try input.read(upToCount: BackupArchive.fileSize + 1),
              bytes.count == BackupArchive.fileSize else { throw BackupError.damaged }
        return bytes
    }

    func reader(words: String, check: () throws -> Void) throws -> StreamingBackup.Reader {
        let reader = try StreamingBackup.open(url, id: id, words: words, check: check)
        do {
            let catalog = try BackupContents.portableCatalog(reader.catalog, resources: Set(reader.lengths.keys))
            // IDs 1–12 are reserved for exact Version 1 fixture bytes.
            for id in catalog.samples where id <= 12 {
                try check()
                guard let source = Bundle.main.url(forResource: "fixture-\(id)", withExtension: "png"),
                      let bytes = try? Data(contentsOf: source), reader.lengths[id] == UInt64(bytes.count),
                      try reader.read(id, offset: 0, count: bytes.count) == bytes else { throw BackupError.damaged }
            }
        } catch is CancellationError { throw CancellationError() }
        catch StoreError.locked { throw StoreError.locked }
        catch { throw BackupError.damaged }
        return reader
    }

    // Verify every resource first, even when the rehearsal only stages one of them.
    private func verifiedSample(words: String) throws -> ResourceInput? {
        try Task.checkCancellation()
        if isLegacy {
            let contents = try BackupArchive.open(legacyBytes(), id: id, words: words)
            return contents.originals.values.min { $0.count < $1.count }.map(ResourceInput.legacy)
        }
        let reader = try reader(words: words, check: Task.checkCancellation)
        try reader.verify(check: Task.checkCancellation)
        // Prefer a nonempty original and minimize additional disk use.
        let files = reader.lengths.filter { $0.value > 0 }
        guard let sample = (files.isEmpty ? reader.lengths : files).min(by: { $0.value < $1.value })
        else { return nil }
        return .chunks(sample.value) { try reader.read(sample.key, offset: $0, count: $1) }
    }

    @concurrent func verify(words: String) async throws {
        _ = try verifiedSample(words: words)
        try Task.checkCancellation()
    }

    enum Rehearsal: Equatable, Sendable {
        case empty, compared(bytes: UInt64)
    }

    @concurrent func rehearse(words: String) async throws -> Rehearsal {
        let input = try verifiedSample(words: words)
        try Task.checkCancellation()
        guard let input else { return .empty }
        // Encrypted scratch storage has no slot, persistent key or link to the active library.
        let staging = try MediaStaging(space: nil) // Rehearsal never creates a second vault copy.
        let restored = try staging.copy(input, metadata: MediaMetadata(name: "Sample", typeIdentifier: UTType.data.identifier))
        var offset: UInt64 = 0
        repeat {
            try Task.checkCancellation()
            let count = Int(min(restored.length - offset, UInt64(StreamResource.chunkSize)))
            try autoreleasepool {
                guard try restored.read(offset: offset, count: count) == input.read(offset: offset, count: count)
                else { throw BackupError.damaged }
            }
            offset += UInt64(count)
        } while offset < restored.length
        try Task.checkCancellation()
        return .compared(bytes: restored.length)
    }
}
