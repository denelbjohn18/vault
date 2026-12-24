import CryptoKit
import Foundation
import os

enum StoreError: Error, Equatable {
    case invalidCredential, noMatch, duplicatePattern, duplicateWords
    case missingSalt, unavailable, corrupt, locked, tooLarge
}

struct VaultHandle: Equatable, Sendable {
    fileprivate let token = UUID()
}

struct OpenedVault: Sendable {
    let handle: VaultHandle
    let catalog: Data
    let resources: [Int: Data]
}

// shortcut: One bounded snapshot for synthetic media, switch to streaming before user imports.
private struct Snapshot: Codable, Equatable {
    let catalog: Data
    let resources: [Int: Data]

    func encoded() throws -> Data {
        let limit = 16 * 1024 * 1024
        guard resources.count <= 128, catalog.count <= limit else { throw StoreError.tooLarge }
        var remaining = limit - catalog.count
        for bytes in resources.values {
            guard bytes.count <= remaining else { throw StoreError.tooLarge }
            remaining -= bytes.count
        }
        return try PropertyListEncoder().encode(self)
    }
}

private struct Slot {
    let id: UUID
    let recoverySalt: Data
    var pattern: Data
    var recovery: Data
    var body: Data
    var digest: Data

    // V1 has fixed fields. Each 64-byte master/backup pair adds 32 salt + 12 nonce + 16 tag.
    private static let prefixSize = 1 + 36 + 16
    private static let envelopeSize = 64 + 60
    private static let headerSize = prefixSize + 2 * envelopeSize
    private static let fileLimit = 17 * 1024 * 1024

    private var prefix: Data { Data([1]) + Data(id.uuidString.utf8) + recoverySalt }
    private var header: Data { prefix + pattern + recovery }
    private var patternContext: Data { Data("pattern".utf8) + prefix }
    private var recoveryContext: Data { Data("recovery".utf8) + prefix }
    private func catalogContext(length: Int) -> Data {
        Data("catalog".utf8) + header + withUnsafeBytes(of: UInt32(length).bigEndian) { Data($0) }
    }

    init() throws {
        id = UUID()
        recoverySalt = try VaultCrypto.random(16)
        pattern = Data()
        recovery = Data()
        body = Data()
        digest = Data()
    }

    init(at url: URL, id: UUID) throws {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let bytes = try file.read(upToCount: Self.fileLimit + 1),
              bytes.count <= Self.fileLimit,
              bytes.count >= Self.headerSize + 60 + 32 else { throw StoreError.corrupt }
        self.id = id
        recoverySalt = bytes[37..<Self.prefixSize]
        let split = Self.prefixSize + Self.envelopeSize
        pattern = bytes[Self.prefixSize..<split]
        recovery = bytes[split..<Self.headerSize]
        body = bytes[Self.headerSize..<(bytes.count - 32)]
        // Catch accidental damage even in a slot for which no credential matches.
        digest = Data(SHA256.hash(data: bytes.dropLast(32)))
        guard bytes.starts(with: prefix), bytes.suffix(32) == digest else { throw StoreError.corrupt }
    }

    mutating func wrap(_ keys: Data, patternKey: SymmetricKey, recoveryKey: SymmetricKey?) throws {
        pattern = try VaultCrypto.seal(keys, using: patternKey, context: patternContext)
        if let recoveryKey {
            recovery = try VaultCrypto.seal(keys, using: recoveryKey, context: recoveryContext)
        }
    }

    func unwrap(_ key: SymmetricKey, byWords: Bool) throws -> Data? {
        do {
            return try VaultCrypto.open(byWords ? recovery : pattern, using: key,
                                        context: byWords ? recoveryContext : patternContext)
        } catch CryptoKitError.authenticationFailure {
            return nil
        }
    }

    func snapshot(using master: SymmetricKey) throws -> Snapshot {
        do {
            let plain = try VaultCrypto.open(body, using: master, context: catalogContext(length: body.count))
            return try PropertyListDecoder().decode(Snapshot.self, from: plain)
        } catch {
            throw StoreError.corrupt
        }
    }

    func encode(_ snapshot: Snapshot, using master: SymmetricKey) throws -> Data {
        let plain = try snapshot.encoded()
        let context = catalogContext(length: plain.count + 60)
        let data = try header + VaultCrypto.seal(plain, using: master, context: context)
        return data + Data(SHA256.hash(data: data))
    }
}

actor OfflineStore {
    private struct Session {
        let id: UUID
        let master: SymmetricKey
        let digest: Data
    }

    private struct State {
        let handle = VaultHandle()
        var session: Session?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let root: URL
    private let salt: InstallationSalt

    init(root: URL = URL.applicationSupportDirectory.appending(path: "OfflineVaults"),
         service: String = "com.vault.offline.v1") {
        self.root = root
        salt = InstallationSalt(service: service)
    }

    // Keep lock synchronous even while the writer actor is doing expensive derivations.
    nonisolated func lock() {
        state.withLock { $0 = State() }
    }

    nonisolated func isCurrent(_ handle: VaultHandle) -> Bool {
        state.withLock { $0.handle == handle && $0.session != nil }
    }

    private nonisolated func begin() throws -> VaultHandle {
        try state.withLock {
            guard !Task.isCancelled else { throw StoreError.locked }
            $0 = State()
            return $0.handle
        }
    }

    private func check(_ handle: VaultHandle) throws {
        guard !Task.isCancelled, state.withLock({ $0.handle == handle }) else { throw StoreError.locked }
    }

    func hasVaults() throws -> Bool {
        try !ids().isEmpty
    }

    private func ids() throws -> [UUID] {
        do {
            return try FileManager.default.contentsOfDirectory(atPath: root.path).compactMap { name in
                if name.hasSuffix(".stage"), UUID(uuidString: String(name.dropLast(6))) != nil { return nil }
                guard let id = UUID(uuidString: name), id.uuidString == name else { throw StoreError.corrupt }
                return id
            }
        } catch let error as NSError where error.domain == NSCocoaErrorDomain
            && error.code == CocoaError.fileReadNoSuchFile.rawValue {
            return []
        } catch let error as StoreError {
            throw error
        } catch {
            throw StoreError.unavailable
        }
    }

    private func load(_ id: UUID) throws -> Slot {
        try Slot(at: root.appending(path: id.uuidString), id: id)
    }

    private enum Credential {
        case pattern(SymmetricKey)
        case words(String)
    }

    private struct Match {
        let slot: Slot
        let keys: Data
        let derived: SymmetricKey

        var master: SymmetricKey { SymmetricKey(data: keys.prefix(32)) }
    }

    private func match(_ credential: Credential, handle: VaultHandle) throws -> Match? {
        var result: Match?
        for id in try ids() {
            try check(handle)
            let slot = try load(id)
            let key: SymmetricKey
            let byWords: Bool
            switch credential {
            case .pattern(let derived):
                key = derived
                byWords = false
            case .words(let words):
                key = try VaultCrypto.recoveryKey(words, salt: slot.recoverySalt)
                byWords = true
            }
            if let keys = try slot.unwrap(key, byWords: byWords) {
                guard result == nil else { throw StoreError.corrupt }
                result = Match(slot: slot, keys: keys, derived: key)
            }
        }
        try check(handle)
        return result
    }

    private func perform<T>(_ work: () throws -> T) throws -> T {
        do { return try work() }
        catch let error as StoreError { throw error }
        catch { throw StoreError.unavailable }
    }

    nonisolated(nonsending) func create(pattern: [Int], words: String, catalog: Data) async throws -> OpenedVault {
        try await enroll(pattern: pattern, words: words, catalog: catalog, handle: begin())
    }

    nonisolated(nonsending) func recover(words: String, newPattern: [Int]) async throws -> OpenedVault {
        try await enroll(pattern: newPattern, words: words, catalog: nil, handle: begin())
    }

    private func enroll(pattern: [Int], words: String, catalog: Data?, handle: VaultHandle) throws -> OpenedVault {
        try perform {
            try check(handle)
            let keys: Data
            var slot: Slot
            let snapshot: Snapshot
            let recoveryKey: SymmetricKey
            if let catalog {
                guard try match(.words(words), handle: handle) == nil else { throw StoreError.duplicateWords }
                slot = try Slot()
                keys = try VaultCrypto.random(64)
                snapshot = Snapshot(catalog: catalog, resources: [:])
                recoveryKey = try VaultCrypto.recoveryKey(words, salt: slot.recoverySalt)
            } else {
                guard let found = try match(.words(words), handle: handle) else { throw StoreError.noMatch }
                slot = found.slot
                keys = found.keys
                snapshot = try slot.snapshot(using: found.master)
                recoveryKey = found.derived
            }
            try check(handle)
            // Only a verified recovery can enroll a missing salt over existing slots.
            let deviceSalt = try salt.read(allowEnrollment: catalog == nil || !hasVaults())
            let patternKey = try VaultCrypto.patternKey(pattern, salt: deviceSalt)
            guard try match(.pattern(patternKey), handle: handle) == nil else { throw StoreError.duplicatePattern }
            try slot.wrap(keys, patternKey: patternKey, recoveryKey: catalog == nil ? nil : recoveryKey)
            let master = SymmetricKey(data: keys.prefix(32))
            try commit(slot, snapshot, master, handle) { staged in
                guard try staged.unwrap(patternKey, byWords: false) == keys,
                      try staged.unwrap(recoveryKey, byWords: true) == keys else { throw StoreError.corrupt }
            }
            return OpenedVault(handle: handle, catalog: snapshot.catalog, resources: snapshot.resources)
        }
    }

    nonisolated(nonsending) func unlock(pattern: [Int]) async throws -> OpenedVault {
        try await authenticate(pattern, handle: begin())
    }

    private func authenticate(_ pattern: [Int], handle: VaultHandle) throws -> OpenedVault {
        try perform {
            try check(handle)
            guard try hasVaults() else { throw StoreError.noMatch }
            let key = try VaultCrypto.patternKey(pattern, salt: salt.read(allowEnrollment: false))
            guard let found = try match(.pattern(key), handle: handle) else { throw StoreError.noMatch }
            let snapshot = try found.slot.snapshot(using: found.master)
            try activate(found.slot, found.master, handle) {}
            return OpenedVault(handle: handle, catalog: snapshot.catalog, resources: snapshot.resources)
        }
    }

    func verifyRecovery(words: String) throws {
        try perform {
            let handle = state.withLock { $0.handle }
            guard let found = try match(.words(words), handle: handle) else { throw StoreError.noMatch }
            _ = try found.slot.snapshot(using: found.master)
            try check(handle)
        }
    }

    func save(handle: VaultHandle, catalog: Data, resources: [Int: Data]) throws {
        try perform {
            try check(handle)
            guard let session = state.withLock({ $0.session }) else { throw StoreError.locked }
            let slot = try load(session.id)
            guard slot.digest == session.digest else { throw StoreError.corrupt }
            let snapshot = Snapshot(catalog: catalog, resources: resources)
            try commit(slot, snapshot, session.master, handle) { _ in }
        }
    }

    private func excludeFromBackup(_ url: URL) throws {
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try target.setResourceValues(values)
    }

    private func commit(_ slot: Slot, _ snapshot: Snapshot, _ master: SymmetricKey,
                        _ handle: VaultHandle, verify: (Slot) throws -> Void) throws {
        let bytes = try slot.encode(snapshot, using: master)
        try check(handle)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        try excludeFromBackup(root)
        let temp = root.appending(path: UUID().uuidString + ".stage")
        defer { try? FileManager.default.removeItem(at: temp) }
        try bytes.write(to: temp, options: [.completeFileProtection, .withoutOverwriting])
        try excludeFromBackup(temp)
        let file = try FileHandle(forWritingTo: temp)
        try file.synchronize()
        try file.close()
        let staged = try Slot(at: temp, id: slot.id)
        guard staged.digest == bytes.suffix(32), try staged.snapshot(using: master) == snapshot else {
            throw StoreError.corrupt
        }
        try verify(staged)
        let target = root.appending(path: slot.id.uuidString)
        try activate(staged, master, handle) {
            guard rename(temp.path, target.path) == 0 else { throw StoreError.unavailable }
        }
    }

    // The last generation check and same-directory rename linearize with synchronous lock().
    private func activate(_ slot: Slot, _ master: SymmetricKey, _ handle: VaultHandle,
                          publish: @Sendable () throws -> Void) throws {
        try state.withLock {
            guard !Task.isCancelled, $0.handle == handle else { throw StoreError.locked }
            try publish()
            $0.session = Session(id: slot.id, master: master, digest: slot.digest)
        }
    }
}
