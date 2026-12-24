import CryptoKit
import Foundation
import Testing
@testable import Vault

struct StreamingBackupTests {
    private let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private let id = UUID()
    private let words = "one two three four five six seven eight nine"
    private let catalog = Data("Private album and filenames".utf8)
    private let chunk = UInt64(StreamResource.chunkSize)

    private func open() throws -> StreamingBackup.Reader {
        try StreamingBackup.open(url, id: id, words: words, check: {})
    }

    @Test func streamsLargeOriginalAndPinsTheOpenedFile() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let length = 24 * chunk + 37
        let lengths = [9: length, 2: 0, 17: 12]
        var cursor: UInt64 = 0
        try StreamingBackup.write(to: url, id: id, words: words, catalog: catalog,
                                  lengths: lengths, check: {}) { item, range in
            if item == 17 { return Data(repeating: 0x7f, count: 12) }
            #expect(item == 9 && range.lowerBound == cursor)
            #expect(range.count <= StreamResource.chunkSize)
            cursor = range.upperBound
            return Data(repeating: UInt8(range.lowerBound / chunk), count: range.count)
        }
        #expect(cursor == length)
        let reader = try open()
        try Data([0xff]).write(to: url, options: .atomic)
        #expect(reader.catalog == catalog)
        #expect(reader.lengths == lengths)
        #expect(try reader.read(2, offset: 0, count: 0).isEmpty)
        #expect(try reader.read(17, offset: 0, count: 12) == Data(repeating: 0x7f, count: 12))
        for index in (0...24).reversed() {
            let count = index == 24 ? 37 : Int(chunk)
            let value = try reader.read(9, offset: UInt64(index) * chunk, count: count)
            #expect(value == Data(repeating: UInt8(index), count: count))
        }
        #expect(throws: BackupError.damaged) { try reader.read(1, offset: 0, count: 0) }
        #expect(throws: BackupError.damaged) { try reader.read(9, offset: 1, count: Int(chunk)) }
        #expect(throws: BackupError.damaged) { try reader.read(9, offset: 0, count: 1) }
        #expect(throws: BackupError.damaged) { try reader.read(9, offset: .max, count: .max) }
        var checks = 0
        #expect(throws: CancellationError.self) {
            try reader.verify {
                checks += 1
                if checks == 3 { throw CancellationError() }
            }
        }
        try reader.verify(check: {})
    }

    @Test func authenticatesHeaderManifestAndEveryChunk() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let marker = Data("Secret original bytes".utf8)
        try StreamingBackup.write(to: url, id: id, words: words, catalog: catalog,
                                  lengths: [3: 2 * chunk, 4: chunk], check: {}) { _, range in
            marker + Data(count: range.count - marker.count)
        }
        let bytes = try Data(contentsOf: url)
        #expect(bytes.starts(with: Data(id.uuidString.utf8) + Data([0x56, 0x42, 0x4b, 2])))
        for clear in [catalog, marker, Data(words.utf8)] {
            #expect(bytes.range(of: clear) == nil)
        }
        #expect(throws: BackupError.wrongWords) {
            try StreamingBackup.open(url, id: id, words: "zero two three four five six seven eight nine", check: {})
        }
        let other = UUID()
        try (Data(other.uuidString.utf8) + bytes.dropFirst(36)).write(to: url)
        #expect(throws: BackupError.wrongWords) {
            try StreamingBackup.open(url, id: other, words: words, check: {})
        }
        let stride = Int(chunk) + 60
        let first = bytes.count - 3 * stride
        for offset in [0, 39, first - 1] {
            var changed = bytes
            changed[offset] ^= 1
            try changed.write(to: url)
            #expect(throws: BackupError.damaged) { try open() }
        }
        for changed in [Data(bytes.dropLast()), bytes + Data([0])] {
            try changed.write(to: url)
            #expect(throws: BackupError.damaged) { try open() }
        }
        for destination in [first + stride, first + 2 * stride] {
            var changed = bytes
            let a = first..<(first + stride)
            let b = destination..<(destination + stride)
            changed.replaceSubrange(a, with: bytes[b])
            changed.replaceSubrange(b, with: bytes[a])
            try changed.write(to: url)
            let reader = try open()
            #expect(throws: BackupError.damaged) { try reader.verify(check: {}) }
        }
        var changed = bytes
        changed[bytes.count - 1] ^= 1
        try changed.write(to: url)
        let reader = try open()
        #expect(throws: BackupError.damaged) { try reader.verify(check: {}) }
    }

    @Test func cleansFailedWritesAndNeverReplacesAnExistingFile() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        var reads = 0
        #expect(throws: CancellationError.self) {
            try StreamingBackup.write(to: url, id: id, words: words, catalog: catalog,
                                      lengths: [7: chunk + 1], check: {
                if reads == 1 { throw CancellationError() }
            }) { _, range in
                reads += 1
                return Data(count: range.count)
            }
        }
        #expect(reads == 1 && !FileManager.default.fileExists(atPath: url.path))
        #expect(throws: BackupError.damaged) {
            try StreamingBackup.write(to: url, id: id, words: words, catalog: catalog,
                                      lengths: [7: 2], check: {}) { _, _ in Data([1]) }
        }
        #expect(!FileManager.default.fileExists(atPath: url.path))
        for lengths in [[7: UInt64.max], Dictionary(uniqueKeysWithValues: (0...LibraryCatalog.resourceLimit).map { ($0, UInt64(0)) })] {
            #expect(throws: BackupError.tooLarge) {
                try StreamingBackup.write(to: url, id: id, words: words, catalog: catalog,
                                          lengths: lengths, check: {}) { _, _ in Data() }
            }
        }
        func saveEmpty() throws {
            try StreamingBackup.write(to: url, id: id, words: words, catalog: catalog,
                                      lengths: [:], check: {}) { _, _ in throw BackupError.damaged }
        }
        try saveEmpty()
        let saved = try Data(contentsOf: url)
        #expect(throws: (any Error).self) { try saveEmpty() }
        #expect(try Data(contentsOf: url) == saved)
        let reader = try open()
        #expect(reader.lengths.isEmpty && reader.catalog == catalog)
        try reader.verify(check: {})
    }

    @Test func rejectsMalformedAuthenticatedLengthsBeforeReadingMedia() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let salt = try VaultCrypto.random(32)
        let header = Data(id.uuidString.utf8) + Data([0x56, 0x42, 0x4b, 2]) + salt
        let recovery = try VaultCrypto.recoveryKey(words, salt: salt)
        let key = try VaultCrypto.random(32)
        func field(_ value: UInt64) -> Data { withUnsafeBytes(of: value.bigEndian) { Data($0) } }
        func makeTicket(size: UInt64) throws -> Data {
            try header + VaultCrypto.seal(key + field(size), using: recovery,
                                          context: Data("Vault.backup.2.key".utf8) + header)
        }
        try makeTicket(size: .max).write(to: url)
        #expect(throws: BackupError.damaged) { try open() }
        let malformed: [[UInt64]] = [[.max], [1, 7], [2, 7, 0, 7, 0], [1, .max, 0], [1, 7, .max]]
        for fields in malformed {
            let payload = fields.map(field).reduce(Data(), +)
            let ticket = try makeTicket(size: UInt64(payload.count + 60))
            let body = try VaultCrypto.seal(payload, using: SymmetricKey(data: key),
                                            context: Data("Vault.backup.2.manifest".utf8) + ticket)
            try (ticket + body).write(to: url)
            #expect(throws: BackupError.damaged) { try open() }
        }
    }
}
