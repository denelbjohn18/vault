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

    private func file(_ number: Int) throws -> BackupFile {
        let id = UUID()
        return try BackupFile(id: id, ciphertext: BackupArchive.seal(sample(number), id: id, words: words))
    }

    @Test func portableFileAuthenticatesTheArchiveIDAndContents() async throws {
        let original = try file(2)
        let url = URL.temporaryDirectory.appending(path: "\(UUID()).vaultbackup")
        defer { try? FileManager.default.removeItem(at: url) }
        let bytes = original.bytes
        #expect(bytes.count == 10_000_036)
        try bytes.write(to: url)
        let imported = try await BackupFile.read(url)
        try await imported.verify(words: words.uppercased())
        #expect(imported.id == original.id)
        #expect(imported.ciphertext == original.ciphertext)
        await #expect(throws: BackupError.wrongWords) { try await imported.verify(words: self.wrong) }
        try BackupFile(id: UUID(), ciphertext: original.ciphertext).bytes.write(to: url)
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
}
