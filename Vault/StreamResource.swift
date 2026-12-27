import CryptoKit
import Foundation

/// A fresh file, identity and key for each immutable original. Only the sealed catalog stores the key.
struct StreamResource: Codable, Equatable, Sendable {
    static let chunkSize = 1 << 20
    static let maxLength: UInt64 = 1 << 38
    private static let tagSize = 16

    let revision: UUID
    let length: UInt64
    private let key: Data

    init(length: UInt64) throws {
        guard length <= Self.maxLength else { throw StoreError.tooLarge }
        self.revision = UUID()
        self.length = length
        self.key = try VaultCrypto.random(32)
    }

    var valid: Bool { length <= Self.maxLength && key.count == 32 }
    private static func chunkCount(_ length: UInt64) -> UInt64 {
        length == 0 ? 0 : (length - 1) / UInt64(chunkSize) + 1
    }

    static func storedLength(_ length: UInt64) -> UInt64 {
        length + chunkCount(length) * UInt64(tagSize)
    }

    private var chunks: UInt64 { Self.chunkCount(length) }
    private var physicalLength: UInt64 { Self.storedLength(length) }

    private func size(of index: UInt64) -> Int {
        Int(min(UInt64(Self.chunkSize), length - index * UInt64(Self.chunkSize)))
    }

    private func nonce(_ index: UInt64) throws -> AES.GCM.Nonce {
        try AES.GCM.Nonce(data: Data(repeating: 0, count: 4) + Self.bytes(index))
    }

    private static func bytes(_ number: UInt64) -> Data {
        withUnsafeBytes(of: number.bigEndian) { Data($0) }
    }

    private func context(vault: UUID, id: Int, index: UInt64) -> Data {
        var data = Data("Vault.original.2".utf8)
        data.append(contentsOf: vault.uuidString.utf8)
        data.append(contentsOf: revision.uuidString.utf8)
        data.append(Self.bytes(UInt64(bitPattern: Int64(id))))
        data.append(Self.bytes(length))
        data.append(Self.bytes(index))
        data.append(Self.bytes(UInt64(size(of: index))))
        return data
    }

    // The original's key stays inside the sealed catalog. VaultCrypto derives a fresh
    // thumbnail key for every write, including regeneration of the same revision.
    private func thumbnailContext(_ vault: UUID, _ id: Int) -> Data {
        Data("Vault.thumbnail.1/\(vault.uuidString)/\(id)/\(revision.uuidString)".utf8)
    }

    func sealThumbnail(_ data: Data, vault: UUID, id: Int) throws -> Data {
        try VaultCrypto.seal(data, using: SymmetricKey(data: key), context: thumbnailContext(vault, id))
    }

    func openThumbnail(_ data: Data, vault: UUID, id: Int) throws -> Data {
        try VaultCrypto.open(data, using: SymmetricKey(data: key), context: thumbnailContext(vault, id))
    }

    // Only initialization can seal bytes. A decoded or previously staged key is read-only.
    init(vault: UUID, id: Int, source: ResourceInput, destination: (UUID, UInt64) throws -> URL,
         check: () throws -> Void) throws {
        try self.init(length: source.length)
        let destination = try destination(revision, length)
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        let symmetricKey = SymmetricKey(data: key)
        var expected = SHA256()
        for index in 0..<chunks {
            try check()
            try autoreleasepool {
                let plain = try source.read(offset: index * UInt64(Self.chunkSize), count: size(of: index))
                expected.update(data: plain)
                let sealed = try AES.GCM.seal(plain, using: symmetricKey, nonce: nonce(index),
                                              authenticating: context(vault: vault, id: id, index: index))
                try output.write(contentsOf: sealed.ciphertext)
                try output.write(contentsOf: sealed.tag)
            }
        }
        try source.requireEnd()
        try output.synchronize()
        try output.close()
        try check()

        let input = try reader(destination)
        defer { try? input.close() }
        // Compare the pinned source again to catch in-place changes, including same-length edits.
        if case .file(let sourceFile) = source { try sourceFile.seek(toOffset: 0) }
        var actual = SHA256()
        for index in 0..<chunks {
            try check()
            try autoreleasepool {
                let plain = try decrypt(input, vault: vault, id: id, index: index)
                if case .file(let sourceFile) = source {
                    guard try sourceFile.exactBytes(plain.count) == plain else { throw StoreError.corrupt }
                }
                actual.update(data: plain)
            }
        }
        try source.requireEnd()
        guard actual.finalize() == expected.finalize() else { throw StoreError.corrupt }
    }

    // Review may have lasted minutes. Authenticate every chunk again before publication,
    // including a length check for empty originals, without sealing the bytes a second time.
    func verify(at url: URL, vault: UUID, id: Int, check: () throws -> Void) throws {
        let file = try reader(url)
        defer { try? file.close() }
        for index in 0..<chunks {
            try check()
            try autoreleasepool { _ = try decrypt(file, vault: vault, id: id, index: index) }
        }
        try check()
    }

    /// One request spans at most two authenticated chunks. No bytes escape on a partial failure.
    func read(from url: URL, vault: UUID, id: Int, range: Range<UInt64>,
              check: () throws -> Void) throws -> Data {
        guard valid, range.upperBound <= length else { throw StoreError.corrupt }
        guard range.upperBound - range.lowerBound <= UInt64(Self.chunkSize) else { throw StoreError.tooLarge }
        let file = try reader(url)
        defer { try? file.close() }
        var result = Data()
        var cursor = range.lowerBound
        while cursor < range.upperBound {
            try check()
            let index = cursor / UInt64(Self.chunkSize)
            let offset = Int(cursor % UInt64(Self.chunkSize))
            let plain = try decrypt(file, vault: vault, id: id, index: index)
            let count = min(plain.count - offset, Int(range.upperBound - cursor))
            result.append(plain[offset..<(offset + count)])
            cursor += UInt64(count)
        }
        try check()
        return result
    }

    private func reader(_ url: URL) throws -> FileHandle {
        let file = try FileHandle(forReadingFrom: url)
        guard try file.seekToEnd() == physicalLength else {
            try? file.close()
            throw StoreError.corrupt
        }
        return file
    }

    private func decrypt(_ file: FileHandle, vault: UUID, id: Int, index: UInt64) throws -> Data {
        try file.seek(toOffset: index * UInt64(Self.chunkSize + Self.tagSize))
        let bytes = try file.exactBytes(size(of: index) + Self.tagSize)
        do {
            let box = try AES.GCM.SealedBox(nonce: nonce(index), ciphertext: bytes.dropLast(Self.tagSize),
                                             tag: bytes.suffix(Self.tagSize))
            return try AES.GCM.open(box, using: SymmetricKey(data: key),
                                    authenticating: context(vault: vault, id: id, index: index))
        } catch { throw StoreError.corrupt }
    }
}

private extension FileHandle {
    func exactBytes(_ count: Int) throws -> Data {
        var result = Data()
        while result.count < count {
            guard let next = try read(upToCount: count - result.count), !next.isEmpty else {
                throw StoreError.corrupt
            }
            result.append(next)
        }
        return result
    }
}

enum ResourceInput {
    case file(FileHandle)
    case legacy(Data)
    case chunks(UInt64, (UInt64, Int) throws -> Data)

    var length: UInt64 {
        get throws {
            switch self {
            case .legacy(let bytes): return UInt64(bytes.count)
            case .chunks(let length, _): return length
            case .file(let file):
                let size = try file.seekToEnd()
                try file.seek(toOffset: 0)
                return size
            }
        }
    }

    func read(offset: UInt64, count: Int) throws -> Data {
        switch self {
        case .chunks(_, let read):
            let bytes = try read(offset, count)
            guard bytes.count == count else { throw StoreError.corrupt }
            return bytes
        case .legacy(let bytes): return bytes.subdata(in: Int(offset)..<(Int(offset) + count))
        case .file(let file): return try file.exactBytes(count)
        }
    }

    func requireEnd() throws {
        if case .file(let file) = self, let extra = try file.read(upToCount: 1), !extra.isEmpty {
            throw StoreError.corrupt
        }
    }
}
