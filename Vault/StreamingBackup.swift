import CryptoKit
import Darwin
import Foundation

enum StreamingBackup {
    private static let overhead = 60 // VaultCrypto salt, nonce and tag.
    private static let chunkSize = UInt64(StreamResource.chunkSize)
    private static let itemLimit = LibraryCatalog.resourceLimit
    private static let catalogLimit = LibraryCatalog.catalogLimit

    // Size the same catalog and resources we export, without reading any originals.
    struct Plan: Sendable {
        let catalog: Data
        let lengths: [Int: UInt64]

        init(catalog: LibraryCatalog, lengths: [Int: UInt64]) throws {
            var catalog = catalog
            var lengths = lengths
            catalog.backupPreview = false
            if let trash = catalog.trash, !trash.isEmpty {
                for id in try catalog.purge(trash) { lengths[id] = nil }
            }
            self.catalog = try PropertyListEncoder().encode(catalog)
            self.lengths = lengths
        }

        var byteCount: UInt64 {
            // Prefix, salt, sealed envelope, then a sealed manifest with one pair per resource.
            let ticket = 40 + 32 + 40 + overhead
            let manifest = 8 + 16 * lengths.count + catalog.count + overhead
            return lengths.values.reduce(UInt64(ticket + manifest)) { $0 + storedLength($1) }
        }
    }

    @concurrent static func estimatedSize(catalog: LibraryCatalog, lengths: [Int: UInt64]) async throws -> UInt64 {
        try Plan(catalog: catalog, lengths: lengths).byteCount
    }

    private static func storedLength(_ length: UInt64) -> UInt64 {
        length + ((length + chunkSize - 1) / chunkSize) * UInt64(overhead)
    }

    private static func prefix(_ id: UUID) -> Data {
        Data(id.uuidString.utf8) + Data([0x56, 0x42, 0x4b, 2])
    }

    private static func bytes(_ value: UInt64) -> Data {
        withUnsafeBytes(of: value.bigEndian) { Data($0) }
    }

    private static func keyContext(_ header: Data) -> Data {
        Data("Vault.backup.2.key".utf8) + header
    }

    private static func manifestContext(_ ticket: Data) -> Data {
        Data("Vault.backup.2.manifest".utf8) + ticket
    }

    private static func chunkContext(_ binding: Data, id: Int, length: UInt64, offset: UInt64) -> Data {
        Data("Vault.backup.2.chunk".utf8) + binding + bytes(UInt64(id)) + bytes(length)
            + bytes(offset / chunkSize) + bytes(min(chunkSize, length - offset))
    }

    private static func forEachChunk(_ lengths: [Int: UInt64], check: () throws -> Void,
                                     body: (Int, UInt64, Range<UInt64>) throws -> Void) throws {
        for (id, length) in lengths.sorted(by: { $0.key < $1.key }) {
            var offset: UInt64 = 0
            while offset < length {
                try check()
                let end = min(offset + chunkSize, length)
                try autoreleasepool { try body(id, length, offset..<end) }
                offset = end
            }
        }
        try check()
    }

    static func write(to url: URL, id: UUID, words: String, catalog: Data, lengths: [Int: UInt64],
                      check: () throws -> Void, read: (Int, Range<UInt64>) throws -> Data) throws {
        try check()
        guard url.isFileURL else { throw BackupError.unavailable }
        guard RecoveryWords.validLength(words) else { throw BackupError.wrongWords }
        guard lengths.count <= itemLimit, catalog.count <= catalogLimit,
              lengths.values.allSatisfy({ $0 <= StreamResource.maxLength }) else { throw BackupError.tooLarge }

        // Big-endian UInt64 count, sorted (ID, length) pairs, then the catalog.
        var manifest = bytes(UInt64(lengths.count))
        for (item, length) in lengths.sorted(by: { $0.key < $1.key }) {
            guard item >= 0 else { throw BackupError.damaged }
            manifest.append(bytes(UInt64(item)))
            manifest.append(bytes(length))
        }
        manifest.append(catalog)
        let salt = try VaultCrypto.random(32)
        let header = prefix(id) + salt
        let recovery = try VaultCrypto.recoveryKey(words, salt: salt)
        try check()
        var envelope = try VaultCrypto.random(32)
        defer { envelope.resetBytes(in: envelope.indices) }
        let key = SymmetricKey(data: envelope)
        envelope.append(bytes(UInt64(manifest.count + overhead)))
        let ticket = try header + VaultCrypto.seal(envelope, using: recovery, context: keyContext(header))
        let sealed = try VaultCrypto.seal(manifest, using: key, context: manifestContext(ticket))
        let binding = ticket + Data(SHA256.hash(data: sealed))

        try Data().write(to: url, options: [.completeFileProtection, .withoutOverwriting])
        var finished = false
        defer { if !finished { _ = unlink(url.path) } }
        let output = try FileHandle(forWritingTo: url)
        defer { try? output.close() }
        try output.write(contentsOf: ticket)
        try output.write(contentsOf: sealed)
        try forEachChunk(lengths, check: check) { item, length, range in
            let plain = try read(item, range)
            guard plain.count == range.count else { throw BackupError.damaged }
            let context = chunkContext(binding, id: item, length: length, offset: range.lowerBound)
            try output.write(contentsOf: VaultCrypto.seal(plain, using: key, context: context))
        }
        try output.synchronize()
        try output.close()
        try check()
        finished = true
    }

    private static func exact(_ input: FileHandle, _ count: Int) throws -> Data {
        var data = Data()
        while data.count < count {
            guard let next = try input.read(upToCount: count - data.count), !next.isEmpty else {
                throw BackupError.damaged
            }
            data.append(next)
        }
        return data
    }

    static func open(_ url: URL, id: UUID, words: String, check: () throws -> Void) throws -> Reader {
        try check()
        guard url.isFileURL else { throw BackupError.unavailable }
        guard RecoveryWords.validLength(words) else { throw BackupError.wrongWords }
        let input = try FileHandle(forReadingFrom: url)
        let expected = prefix(id)
        let header = try exact(input, expected.count + 32)
        guard header.starts(with: expected) else { throw BackupError.damaged }
        let wrapped = try exact(input, 40 + overhead)
        let recovery = try VaultCrypto.recoveryKey(words, salt: header.suffix(32))
        try check()
        var envelope: Data
        do {
            envelope = try VaultCrypto.open(wrapped, using: recovery, context: keyContext(header))
        } catch CryptoKitError.authenticationFailure {
            throw BackupError.wrongWords
        }
        defer { envelope.resetBytes(in: envelope.indices) }
        let key = SymmetricKey(data: envelope.prefix(32))
        let size = envelope.suffix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        guard size >= overhead + 8, size <= overhead + 8 + 16 * itemLimit + catalogLimit else {
            throw BackupError.damaged
        }
        let ticket = header + wrapped
        let sealed = try exact(input, Int(size))
        guard var manifest = try? VaultCrypto.open(sealed, using: key, context: manifestContext(ticket))
        else { throw BackupError.damaged }

        func next() throws -> UInt64 {
            guard manifest.count >= 8 else { throw BackupError.damaged }
            defer { manifest = manifest.dropFirst(8) }
            return manifest.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        }
        let count = try next()
        guard count <= itemLimit else { throw BackupError.damaged }
        var lengths: [Int: UInt64] = [:]
        var offsets: [Int: UInt64] = [:]
        var end = try input.offset()
        var previous = -1
        for _ in 0..<count {
            guard let item = Int(exactly: try next()), item > previous else { throw BackupError.damaged }
            let length = try next()
            guard length <= StreamResource.maxLength else { throw BackupError.damaged }
            previous = item
            lengths[item] = length
            offsets[item] = end
            // 20,000 resources at up to 256 GiB plus chunk overhead stay below 2^53 bytes.
            end += storedLength(length)
        }
        guard manifest.count <= catalogLimit, try input.seekToEnd() == end else { throw BackupError.damaged }
        try check()
        return Reader(input: input, key: key, binding: ticket + Data(SHA256.hash(data: sealed)),
                      catalog: Data(manifest), lengths: lengths, offsets: offsets, end: end)
    }

    final class Reader {
        let catalog: Data
        let lengths: [Int: UInt64]
        private let input: FileHandle
        private let key: SymmetricKey
        private let binding: Data
        private let offsets: [Int: UInt64]
        private let end: UInt64

        fileprivate init(input: FileHandle, key: SymmetricKey, binding: Data, catalog: Data,
                         lengths: [Int: UInt64], offsets: [Int: UInt64], end: UInt64) {
            self.input = input
            self.key = key
            self.binding = binding
            self.catalog = catalog
            self.lengths = lengths
            self.offsets = offsets
            self.end = end
        }

        deinit { try? input.close() }

        func read(_ id: Int, offset: UInt64, count: Int) throws -> Data {
            guard let length = lengths[id], let start = offsets[id], offset <= length,
                  offset % chunkSize == 0, count == min(chunkSize, length - offset) else {
                throw BackupError.damaged
            }
            if count == 0 { return Data() }
            try input.seek(toOffset: start + offset + (offset / chunkSize) * UInt64(overhead))
            let sealed = try exact(input, count + overhead)
            let context = chunkContext(binding, id: id, length: length, offset: offset)
            guard let plain = try? VaultCrypto.open(sealed, using: key, context: context)
            else { throw BackupError.damaged }
            return plain
        }

        func verify(check: () throws -> Void) throws {
            try forEachChunk(lengths, check: check) { item, _, range in
                _ = try read(item, offset: range.lowerBound, count: range.count)
            }
            guard try input.seekToEnd() == end else { throw BackupError.damaged }
        }
    }
}
