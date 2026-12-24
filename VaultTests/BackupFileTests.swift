import Foundation
import Testing
@testable import Vault

struct BackupFileTests {
    private let words = "one two three four five six seven eight nine"
    private let wrong = "zero two three four five six seven eight nine"

    private func sample(_ number: Int) throws -> BackupContents {
        let url = try #require(Bundle.main.url(forResource: "fixture-\(number)", withExtension: "png"))
        let catalog = LibraryCatalog(samples: [number], folders: ["Trip": [number]])
        return try BackupContents(catalog: PropertyListEncoder().encode(catalog),
                                  originals: [number: Data(contentsOf: url)])
    }

    @Test func portableFileAuthenticatesTheArchiveIDAndContents() async throws {
        let id = UUID()
        let ciphertext = try BackupArchive.seal(sample(2), id: id, words: words)
        let url = URL.temporaryDirectory.appending(path: "\(UUID()).vaultbackup")
        defer { try? FileManager.default.removeItem(at: url) }
        let bytes = Data(id.uuidString.utf8) + ciphertext
        #expect(bytes.count == 10_000_036)
        try bytes.write(to: url)
        let imported = try await BackupFile.read(url)
        try await imported.verify(words: words.uppercased())
        let sampleSize = try #require(try sample(2).originals[2]).count
        #expect(try await imported.rehearse(words: words) == .compared(bytes: UInt64(sampleSize)))
        #expect(imported.id == id)
        #expect(try imported.legacyBytes() == ciphertext)
        await #expect(throws: BackupError.wrongWords) { try await imported.verify(words: self.wrong) }
        try (Data(UUID().uuidString.utf8) + ciphertext).write(to: url)
        await #expect(throws: BackupError.wrongWords) { try await BackupFile.read(url).verify(words: self.words) }
        var damaged = bytes
        damaged[damaged.count - 1] ^= 1
        try damaged.write(to: url)
        await #expect(throws: BackupError.damaged) { try await BackupFile.read(url).verify(words: self.words) }
        for invalid in [bytes.dropLast(), bytes + Data([0]), Data(count: bytes.count)] {
            try invalid.write(to: url)
            await #expect(throws: BackupError.damaged) { try await BackupFile.read(url) }
        }
    }

    @Test func rehearsalChecksAllFilesAndHandlesEmptyBackups() async throws {
        for lengths: [Int: UInt64] in [[:], [13: 0], [13: 0, 14: 1_048_585, 15: 1_048_586]] {
            let backup = try BackupFile(id: UUID())
            let media = lengths.mapValues { _ in MediaMetadata(name: "Example", typeIdentifier: "public.data") }
            let catalog = LibraryCatalog(samples: lengths.keys.sorted(), media: media)
            try StreamingBackup.write(to: backup.url, id: backup.id, words: words,
                                      catalog: PropertyListEncoder().encode(catalog), lengths: lengths,
                                      check: Task.checkCancellation) { id, range in
                Data(repeating: UInt8(id), count: range.count)
            }
            let bytes = try Data(contentsOf: backup.url)
            let result = try await backup.rehearse(words: words)
            if lengths.isEmpty { #expect(result == .empty) }
            else { #expect(result == .compared(bytes: lengths[14] ?? 0)) }
            #expect(try Data(contentsOf: backup.url) == bytes)
            if lengths.count > 1 {
                // The final byte belongs to a different resource from the restored sample.
                var damaged = bytes
                damaged[damaged.count - 1] ^= 1
                try damaged.write(to: backup.url)
                await #expect(throws: BackupError.damaged) { try await backup.rehearse(words: self.words) }
            }
        }
    }
}
