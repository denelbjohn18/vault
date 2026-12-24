import SwiftUI

// Plaintext is staged only after the person has reviewed and confirmed this exact selection.
struct OriginalExport: Sendable {
    private let folder: TransferFolder
    let files: [File]
    var urls: [URL] { files.map(\.url) }

    struct File: Transferable {
        let url: URL
        let item: ExportItem

        static var transferRepresentation: some TransferRepresentation {
            FileRepresentation(exportedContentType: .data) { file in
                guard await file.item.mayExport else { throw CancellationError() }
                return SentTransferredFile(file.url)
            }.suggestedFileName { $0.url.lastPathComponent }
        }
    }

    @concurrent static func prepare(_ items: [ExportItem], library: SampleLibrary) async throws -> Self {
        guard !items.isEmpty, await library.isUnlocked else { throw StoreError.locked }
        let folder = try TransferFolder()
        let lengths = await library.lengths
        var files: [File] = []
        for item in items {
            try Task.checkCancellation()
            guard let length = lengths[item.id], await item.mayExport else { throw StoreError.locked }
            let destination = folder.url.appending(component: item.filename)
            try Data().write(to: destination, options: [.completeFileProtection, .withoutOverwriting])
            let output = try FileHandle(forWritingTo: destination)
            defer { try? output.close() }
            if length == 0 { _ = try await library.read(item.id, range: 0..<0) }
            var offset: UInt64 = 0
            while offset < length {
                let end = min(offset + UInt64(StreamResource.chunkSize), length)
                let bytes = try await library.read(item.id, range: offset..<end)
                guard await item.mayExport else { throw StoreError.locked }
                try Task.checkCancellation()
                try output.write(contentsOf: bytes)
                offset = end
            }
            try output.close()
            files.append(File(url: destination, item: item))
        }
        try Task.checkCancellation()
        guard await library.isUnlocked else { throw StoreError.locked }
        return Self(folder: folder, files: files)
    }

    func discard() { try? FileManager.default.removeItem(at: folder.url) }
}
