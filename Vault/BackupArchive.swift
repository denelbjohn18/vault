import CryptoKit
import Foundation

struct BackupContents: Equatable, Sendable {
    let catalog: Data
    let originals: [Int: Data]

    fileprivate static let catalogLimit = 64 * 1024
    fileprivate static let originalLimit = 128 * 1024
    fileprivate static let sampleIDs = 1...12

    // A binary plist can reference the same long array from many folders.
    private struct FolderBounds: Decodable {
        let folders: [String: Members]

        struct Members: Decodable {
            let count: Int
            init(from decoder: Decoder) throws {
                guard let count = try decoder.unkeyedContainer().count,
                      count <= LibraryCatalog.itemLimit else { throw BackupError.damaged }
                self.count = count
            }
        }
    }

    static func portableCatalog(_ catalog: Data, resources: Set<Int>) throws -> LibraryCatalog {
        let decoder = PropertyListDecoder()
        guard let bounds = try? decoder.decode(FolderBounds.self, from: catalog)
        else { throw BackupError.damaged }
        guard bounds.folders.count <= LibraryCatalog.folderLimit,
              bounds.folders.keys.allSatisfy({ $0.utf8.count <= LibraryCatalog.folderNameLimit })
        else { throw BackupError.tooLarge }
        guard bounds.folders.values.reduce(0, { $0 + $1.count }) <= LibraryCatalog.itemLimit
        else { throw BackupError.damaged }
        do {
            let library = try decoder.decode(LibraryCatalog.self, from: catalog)
            try library.validate(resourceIDs: resources)
            return library
        } catch { throw BackupError.damaged }
    }

    func validate() throws {
        guard catalog.count <= Self.catalogLimit, originals.count <= Self.sampleIDs.count,
              originals.values.allSatisfy({ $0.count <= Self.originalLimit })
        else { throw BackupError.tooLarge }
        _ = try Self.portableCatalog(catalog, resources: Set(originals.keys))
        for (id, bytes) in originals {
            guard let url = Bundle.main.url(forResource: "fixture-\(id)", withExtension: "png"),
                  let sample = try? Data(contentsOf: url) else { throw BackupError.unavailable }
            guard bytes == sample else { throw BackupError.damaged }
        }
    }
}

enum BackupArchive {
    static let fileSize = 10_000_000
    private static let version = Data([0x56, 0x42, 0x4b, 1])
    private static let prefixSize = version.count + 32
    private static let overhead = 60 // VaultCrypto salt, nonce and tag.
    static let ticketSize = prefixSize + 32 + overhead
    private static let payloadSize = fileSize - ticketSize - overhead

    private static func keyContext(_ id: UUID, _ prefix: Data) -> Data {
        Data("Vault.backup.key.\(id.uuidString)".utf8) + prefix
    }

    private static func payloadContext(_ ticket: Data) -> Data {
        Data("Vault.backup.payload".utf8) + ticket
    }

    static func seal(_ contents: BackupContents, id: UUID, words: String) throws -> Data {
        try contents.validate()
        guard RecoveryWords.validLength(words) else { throw BackupError.wrongWords }
        let salt = try VaultCrypto.random(32)
        let prefix = version + salt
        let recovery = try VaultCrypto.recoveryKey(words, salt: salt)
        var key = try VaultCrypto.random(32)
        defer { key.resetBytes(in: key.indices) }
        let ticket = try prefix + VaultCrypto.seal(key, using: recovery, context: keyContext(id, prefix))

        // V1 has 13 big-endian length-prefixed fields, then authenticated zero padding.
        var payload = Data(capacity: payloadSize)
        func append(_ bytes: Data) {
            withUnsafeBytes(of: UInt32(bytes.count).bigEndian) { payload.append(contentsOf: $0) }
            payload.append(bytes)
        }
        append(contents.catalog)
        for id in BackupContents.sampleIDs { append(contents.originals[id] ?? Data()) }
        guard payload.count <= payloadSize else { throw BackupError.tooLarge }
        payload.count = payloadSize
        let sealed = try VaultCrypto.seal(payload, using: SymmetricKey(data: key), context: payloadContext(ticket))
        guard ticket.count == ticketSize, ticket.count + sealed.count == fileSize else { throw BackupError.unavailable }
        return ticket + sealed
    }

    private static func unwrap(_ ticket: Data, id: UUID, words: String) throws -> SymmetricKey? {
        guard ticket.count == ticketSize, ticket.starts(with: version) else { throw BackupError.damaged }
        guard RecoveryWords.validLength(words) else { return nil }
        let prefix = ticket.prefix(prefixSize)
        let recovery = try VaultCrypto.recoveryKey(words, salt: prefix.dropFirst(version.count))
        do {
            var key = try VaultCrypto.open(ticket.dropFirst(prefixSize), using: recovery, context: keyContext(id, prefix))
            defer { key.resetBytes(in: key.indices) }
            return SymmetricKey(data: key)
        } catch CryptoKitError.authenticationFailure {
            return nil
        }
    }

    static func open(_ ciphertext: Data, id: UUID, words: String) throws -> BackupContents {
        guard ciphertext.count == fileSize else { throw BackupError.damaged }
        let ticket = ciphertext.prefix(ticketSize)
        guard let key = try unwrap(ticket, id: id, words: words) else { throw BackupError.wrongWords }
        guard var payload = try? VaultCrypto.open(ciphertext.dropFirst(ticketSize), using: key,
                                                 context: payloadContext(ticket))
        else { throw BackupError.damaged }
        func read(limit: Int) throws -> Data {
            guard payload.count >= 4 else { throw BackupError.damaged }
            let size = payload.prefix(4).reduce(0) { $0 * 256 + Int($1) }
            payload = payload.dropFirst(4)
            guard size <= limit, size <= payload.count else { throw BackupError.damaged }
            let bytes = Data(payload.prefix(size))
            payload = payload.dropFirst(size)
            return bytes
        }
        let catalog = try read(limit: BackupContents.catalogLimit)
        var originals: [Int: Data] = [:]
        for id in BackupContents.sampleIDs {
            let bytes = try read(limit: BackupContents.originalLimit)
            if !bytes.isEmpty { originals[id] = bytes }
        }
        guard payload == Data(count: payload.count) else { throw BackupError.damaged }
        let contents = BackupContents(catalog: catalog, originals: originals)
        try contents.validate()
        return contents
    }
}
