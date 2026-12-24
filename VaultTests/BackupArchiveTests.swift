import CryptoKit
import Foundation
import Testing
@testable import Vault

struct BackupArchiveTests {
    private let id = UUID()
    private let words = "one two three four five six seven eight nine"

    private func snapshot(_ library: LibraryCatalog) throws -> BackupContents {
        var originals: [Int: Data] = [:]
        for id in library.samples {
            let url = try #require(Bundle.main.url(forResource: "fixture-\(id)", withExtension: "png"))
            originals[id] = try Data(contentsOf: url)
        }
        return try BackupContents(catalog: PropertyListEncoder().encode(library), originals: originals)
    }

    @Test func restoresAllSamplesAndCatalogWithoutLocalKeys() throws {
        let library = LibraryCatalog(samples: Array((1...12).reversed()), favorites: [2, 11],
                                     folders: ["Synthetic folder": [11, 2], "Empty": []], hideFilenames: true)
        let contents = try snapshot(library)
        let file = try BackupArchive.seal(contents, id: id, words: words)
        #expect(file.count == 10_000_000)
        for marker in [Data(words.utf8), Data("Synthetic folder".utf8), contents.catalog, try #require(contents.originals[2])] {
            #expect(file.range(of: marker) == nil)
        }
        #expect(try BackupArchive.open(file, id: id, words: "  " + words + "\n") == contents)
        let wrong = "zero two three four five six seven eight nine"
        #expect(throws: BackupError.wrongWords) { try BackupArchive.open(file, id: UUID(), words: words) }
        #expect(throws: BackupError.wrongWords) { try BackupArchive.open(file, id: id, words: wrong) }
    }

    @Test func rejectsTicketSwapsDamageAndUnknownVersions() throws {
        let empty = try snapshot(LibraryCatalog())
        let file = try BackupArchive.seal(empty, id: id, words: words)
        #expect(file.count == 10_000_000)
        #expect(try BackupArchive.open(file, id: id, words: words) == empty)
        let second = try BackupArchive.seal(empty, id: id, words: words)
        let size = BackupArchive.ticketSize
        #expect(file.prefix(size) != second.prefix(size))
        #expect(throws: BackupError.damaged) {
            try BackupArchive.open(second.prefix(size) + file.dropFirst(size), id: id, words: words)
        }
        #expect(throws: BackupError.damaged) {
            try BackupArchive.open(file.prefix(size - 1), id: id, words: words)
        }
        #expect(throws: BackupError.damaged) { try BackupArchive.open(file.dropLast(), id: id, words: words) }
        #expect(throws: BackupError.damaged) { try BackupArchive.open(file + Data([0]), id: id, words: words) }
        for offset in [3, size - 1, file.count - 17, file.count - 1] {
            var damaged = file
            damaged[offset] ^= 1
            #expect(throws: BackupError.self) { try BackupArchive.open(damaged, id: id, words: words) }
        }
    }

    @Test func acceptsOnlyBoundedCatalogsAndExactBundledOriginals() throws {
        let one = try snapshot(LibraryCatalog(samples: [1]))
        let two = try snapshot(LibraryCatalog(samples: [2]))
        let changed = try #require(one.originals[1]).dropLast() + Data([0])
        for originals in [[:], two.originals, [1: changed], [1: try #require(two.originals[2])]] {
            let invalid = BackupContents(catalog: one.catalog, originals: originals)
            #expect(throws: BackupError.damaged) { try BackupArchive.seal(invalid, id: id, words: words) }
        }
        for invalid in [LibraryCatalog(samples: [1, 1]), LibraryCatalog(samples: [1], favorites: [2]),
                        LibraryCatalog(samples: [1], folders: ["A": [1], "B": [1]]),
                        LibraryCatalog(samples: [1], folders: ["A": Array(repeating: 1, count: 13)])] {
            #expect(throws: BackupError.damaged) { try snapshot(invalid).validate() }
        }
        #expect(throws: BackupError.tooLarge) {
            try BackupContents(catalog: Data(count: 65_537), originals: [:]).validate()
        }
        #expect(throws: BackupError.tooLarge) {
            try BackupContents(catalog: one.catalog, originals: [1: Data(count: 131_073)]).validate()
        }
        let folders = Dictionary(uniqueKeysWithValues: (0...256).map { ("Folder \($0)", [Int]()) })
        #expect(throws: BackupError.tooLarge) { try snapshot(LibraryCatalog(folders: folders)).validate() }
    }

    @Test func rejectsOversizedLengthEvenWhenAuthenticated() throws {
        let salt = try VaultCrypto.random(32)
        let recovery = try VaultCrypto.recoveryKey(words, salt: salt)
        let key = try VaultCrypto.random(32)
        let prefix = Data([0x56, 0x42, 0x4b, 1]) + salt
        let context = Data("Vault.backup.key.\(id.uuidString)".utf8) + prefix
        let ticket = try prefix + VaultCrypto.seal(key, using: recovery, context: context)
        var malformed = Data(count: BackupArchive.fileSize - ticket.count - 60)
        malformed[0] = 0xff
        let payload = try VaultCrypto.seal(malformed, using: SymmetricKey(data: key),
                                           context: Data("Vault.backup.payload".utf8) + ticket)
        #expect(throws: BackupError.damaged) { try BackupArchive.open(ticket + payload, id: id, words: words) }
    }
}
