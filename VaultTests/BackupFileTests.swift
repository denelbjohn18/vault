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
}
