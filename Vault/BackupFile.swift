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
        case .tooLarge: "This backup exceeds the sample build’s size limit."
        case .wrongWords: "Check all nine words and their order. If they’re correct, try another copy of the backup."
        }
    }
}

// The encrypted header authenticates the UUID carried at the start of the portable file.
struct BackupFile: Transferable, Sendable {
    let id: UUID
    let ciphertext: Data

    var bytes: Data { Data(id.uuidString.utf8) + ciphertext }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .vaultBackup) { $0.bytes }
            .suggestedFileName { "Vault-\($0.id.uuidString.prefix(8)).vaultbackup" }
    }

    @concurrent static func read(_ url: URL) async throws -> Self {
        // Only cancel() crosses threads, to release a pending provider request during lock.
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
            result = Result {
                try Task.checkCancellation()
                let limit = BackupArchive.fileSize + 36
                let values = try local.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true,
                      values.fileSize == limit else { throw BackupError.damaged }
                let input = try FileHandle(forReadingFrom: local)
                defer { try? input.close() }
                guard let data = try input.read(upToCount: limit + 1), data.count == limit,
                      let name = String(data: data.prefix(36), encoding: .utf8),
                      let id = UUID(uuidString: name), id.uuidString == name else { throw BackupError.damaged }
                return Self(id: id, ciphertext: Data(data.dropFirst(36)))
            }
        }
        guard let result, error == nil else { throw BackupError.unavailable }
        return try result.get()
    }

    @concurrent func verify(words: String) async throws {
        try Task.checkCancellation()
        _ = try BackupArchive.open(ciphertext, id: id, words: words)
        try Task.checkCancellation()
    }
}
