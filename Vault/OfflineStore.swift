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
    let lengths: [Int: UInt64]
    let isRescue: Bool
}

private struct Snapshot: Codable, Equatable {
    let catalog: Data
    var objects: [Int: StreamResource] = [:]
    var legacy: [Int: Data]?

    // Keep both v1 credential envelopes valid during migration, including the one we didn't use.
    // Older readers must fail closed instead of silently showing or dropping Trash.
    private static let v2 = Data([0x56, 0x4c, 0x54, 2])
    private static let magic = Data([0x56, 0x4c, 0x54, 3])
    private enum CodingKeys: String, CodingKey { case catalog, objects }
    private struct Legacy: Decodable {
        let catalog: Data
        let resources: [Int: Data]
    }

    var revisions: Set<UUID> { Set(objects.values.map(\.revision)) }

    static func decode(_ bytes: Data) throws -> Snapshot {
        let decoder = PropertyListDecoder()
        if bytes.starts(with: Self.magic) || bytes.starts(with: Self.v2) {
            let value = try decoder.decode(Self.self, from: bytes.dropFirst(Self.magic.count))
            let limit = bytes.starts(with: Self.v2) ? 128 : LibraryCatalog.resourceLimit
            guard value.objects.count <= limit, value.catalog.count <= LibraryCatalog.catalogLimit,
                  value.revisions.count == value.objects.count,
                  value.objects.values.allSatisfy(\.valid) else { throw StoreError.corrupt }
            return value
        }
        let old = try decoder.decode(Legacy.self, from: bytes)
        guard old.resources.count <= 128 else { throw StoreError.corrupt }
        return Snapshot(catalog: old.catalog, legacy: old.resources)
    }

    func encoded() throws -> Data {
        guard legacy == nil, objects.count <= LibraryCatalog.resourceLimit, catalog.count <= LibraryCatalog.catalogLimit
        else { throw StoreError.tooLarge }
        return try Self.magic + PropertyListEncoder().encode(self)
    }

    func opened(_ handle: VaultHandle, rescue: Bool = false) -> OpenedVault {
        OpenedVault(handle: handle, catalog: catalog, lengths: objects.mapValues(\.length), isRescue: rescue)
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
    private static let fileLimit = LibraryCatalog.catalogLimit + 8 * 1024 * 1024

    private var prefix: Data { Data([1]) + Data(id.uuidString.utf8) + recoverySalt }
    private var header: Data { prefix + pattern + recovery }
    var encodedBytes: Data { header + body + digest }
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
            return try Snapshot.decode(plain)
        } catch {
            throw StoreError.corrupt
        }
    }

    func encode(_ snapshot: Snapshot, using master: SymmetricKey) throws -> Data {
        let plain = try snapshot.encoded()
        let context = catalogContext(length: plain.count + 60)
        let data = try header + VaultCrypto.seal(plain, using: master, context: context)
        guard data.count + 32 <= Self.fileLimit else { throw StoreError.tooLarge }
        return data + Data(SHA256.hash(data: data))
    }
}

actor OfflineStore {
    private struct Session {
        let id: UUID
        let master: SymmetricKey
        let digest: Data
        let objects: [Int: StreamResource]
        var rescue = false
    }

    private struct State {
        let handle = VaultHandle()
        // Replacing the handle on lock or a new unlock drops the cache, even if an old view survives.
        let thumbnails = ThumbnailCache()
        var session: Session?
        var archive: RescueArchive?
        var mirrorUnavailable = false
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let files: StorageFiles
    private let salt: InstallationSalt
    private let importSpace: ImportSpace
    private let previews: ThumbnailFiles

    init(root: URL = URL.applicationSupportDirectory.appending(path: "OfflineVaults"),
         service: String = "com.vault.offline.v1",
         importSpace: ImportSpace = .device, previews: ThumbnailFiles = .device) {
        self.previews = previews
        self.importSpace = importSpace
        files = StorageFiles(root: root)
        salt = InstallationSalt(service: service)
    }

    // Keep lock synchronous even while the writer actor is doing expensive derivations.
    nonisolated func lock() {
        state.withLock { $0 = State() }
    }

    nonisolated var currentVaultID: UUID? {
        state.withLock { $0.session?.rescue == false ? $0.session?.id : nil }
    }

    nonisolated func needsBackup(_ handle: VaultHandle) -> Bool {
        state.withLock { $0.handle == handle && $0.mirrorUnavailable }
    }

    private func noteMissingMirror(_ handle: VaultHandle, _ missing: Bool) {
        state.withLock { if $0.handle == handle { $0.mirrorUnavailable = missing } }
    }

    nonisolated func isCurrent(_ handle: VaultHandle) -> Bool {
        state.withLock { $0.handle == handle && ($0.session != nil || $0.archive != nil) }
    }

    nonisolated func isArchive(_ handle: VaultHandle) -> Bool {
        state.withLock { $0.handle == handle && $0.archive != nil }
    }

    // A numeric item ID can be reused after a purge, even within one unlock.
    nonisolated func revision(handle: VaultHandle, id: Int) -> UUID? {
        state.withLock { $0.handle == handle ? $0.session?.objects[id]?.revision : nil }
    }

    nonisolated func thumbnails(for handle: VaultHandle) -> ThumbnailCache? {
        state.withLock { $0.handle == handle && $0.session != nil ? $0.thumbnails : nil }
    }

    private nonisolated func begin() throws -> VaultHandle {
        try state.withLock {
            guard !Task.isCancelled else { throw StoreError.locked }
            $0 = State()
            return $0.handle
        }
    }

    private nonisolated func check(_ handle: VaultHandle) throws {
        guard !Task.isCancelled, state.withLock({ $0.handle == handle }) else { throw StoreError.locked }
    }

    func hasVaults() throws -> Bool {
        try perform { try !files.ids(allowDamagedSiblings: true).isEmpty }
    }

    private func load(_ id: UUID) throws -> Slot {
        let slot = try Slot(at: files.slot(id), id: id)
        try checkGeneration(slot)
        return slot
    }

    private func checkGeneration(_ slot: Slot) throws {
        // An unreadable receipt alone should not strand the primary. A different
        // intact copy requires a receipt confirming which generation is current.
        guard (try? files.currentDigest(slot.id)) != slot.digest,
              let copy = try? Slot(at: files.mirror(slot.id), id: slot.id),
              copy.digest != slot.digest else { return }
        throw StoreError.corrupt
    }

    private func verifiedMirror(_ id: UUID) throws -> Slot {
        let slot = try Slot(at: files.mirror(id), id: id)
        guard try files.currentDigest(id) == slot.digest else { throw StoreError.corrupt }
        return slot
    }

    private func ensureMirror(_ slot: Slot, handle: VaultHandle) throws {
        if let copy = try? verifiedMirror(slot.id), copy.digest == slot.digest { return }
        try check(handle)
        let pair = try files.prepareMirror(slot.encodedBytes)
        defer { pair.discard() }
        try check(handle)
        try files.installMirror(pair, for: slot.id)
    }

    // Never run normal enrollment, change a pattern or scan local vaults for
    // a portable backup. A matching phrase on this phone is not a conflict.
    nonisolated(nonsending) func rescue(_ file: BackupFile, words: String) async throws -> OpenedVault {
        try await openArchive(file, words: words, handle: begin())
    }

    private func openArchive(_ file: BackupFile, words: String, handle: VaultHandle) throws -> OpenedVault {
        let archive = try RescueArchive(file: file, words: words) { try self.check(handle) }
        return try activateArchive(archive, handle: handle)
    }

    private func activateArchive(_ archive: RescueArchive, handle: VaultHandle) throws -> OpenedVault {
        try state.withLock {
            guard !Task.isCancelled, $0.handle == handle else { throw StoreError.locked }
            $0.archive = archive
        }
        return OpenedVault(handle: handle, catalog: archive.catalog, lengths: archive.lengths, isRescue: true)
    }

    func copyFromArchive(handle: VaultHandle, selection: Set<Int>, words: String) async throws -> BackupFile {
        guard let archive = state.withLock({ $0.handle == handle ? $0.archive : nil }) else { throw StoreError.locked }
        let file = try await archive.copy(selection, words: words) { try self.check(handle) }
        try check(handle)
        return file
    }

    // Old vaults may have no mirror yet. Prefer an intact primary. Only a
    // receipt-matched spare may stand in for an unreadable primary.
    private func rescueSlot(_ id: UUID) throws -> Slot {
        if let primary = try? Slot(at: files.slot(id), id: id) {
            try checkGeneration(primary)
            return primary
        }
        return try verifiedMirror(id)
    }

    // Explicit recovery only. Never activate the spare for a pattern, publish it
    // over a damaged catalog or reconcile originals against it.
    nonisolated(nonsending) func rescue(words: String) async throws -> OpenedVault {
        try await rescue(words: words, handle: begin())
    }

    private func rescue(words: String, handle: VaultHandle) throws -> OpenedVault {
        try perform {
            var match: Match?
            for id in try files.rescueIDs() {
                try check(handle)
                guard let slot = try? rescueSlot(id) else { continue }
                let key = try VaultCrypto.recoveryKey(words, salt: slot.recoverySalt)
                if let keys = try slot.unwrap(key, byWords: true) {
                    guard match == nil else { throw StoreError.corrupt }
                    match = Match(slot: slot, keys: keys, derived: key)
                }
            }
            try check(handle)
            guard let match else { throw StoreError.noMatch }
            let snapshot = try match.slot.snapshot(using: match.master)
            if let originals = snapshot.legacy {
                return try activateArchive(RescueArchive(catalog: snapshot.catalog, originals: originals), handle: handle)
            }
            try activate(match.slot, match.master, snapshot, handle, rescue: true) {}
            return snapshot.opened(handle, rescue: true)
        }
    }

    private func catalogForReading(_ session: Session) throws -> Slot {
        let slot = try session.rescue ? rescueSlot(session.id) : load(session.id)
        guard slot.digest == session.digest else { throw StoreError.locked }
        return slot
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

    private func match(_ credential: Credential, handle: VaultHandle, reading: Bool = false) throws -> Match? {
        var result: Match?
        var skippedDamage = false
        for id in try files.ids(allowDamagedSiblings: reading) {
            try check(handle)
            let slot: Slot
            do { slot = try load(id) }
            catch StoreError.corrupt where reading {
                skippedDamage = true
                continue
            }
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
        if result == nil && skippedDamage { throw StoreError.corrupt }
        return result
    }

    private func perform<T>(_ work: () throws -> T) throws -> T {
        do { return try files.exclusive(work) }
        catch let error as StoreError { throw error }
        catch let error as BackupError { throw error }
        catch let error as InsufficientImportSpace { throw error }
        catch { throw StoreError.unavailable }
    }

    nonisolated(nonsending) func create(pattern: [Int], words: String, catalog: Data) async throws -> OpenedVault {
        try await enroll(pattern: pattern, words: words, catalog: catalog, handle: begin())
    }

    nonisolated(nonsending) func recover(words: String, newPattern: [Int], vaultID: UUID? = nil) async throws -> OpenedVault {
        try await enroll(pattern: newPattern, words: words, catalog: nil, handle: begin(), vaultID: vaultID)
    }

    nonisolated(nonsending) func restore(_ file: BackupFile, words: String, newPattern: [Int],
                                        beforePublish: @Sendable () throws -> Void = {}) async throws -> OpenedVault {
        try await installBackup(file, words: words, pattern: newPattern,
                                handle: begin(), beforePublish: beforePublish)
    }

    private func installBackup(_ file: BackupFile, words: String, pattern: [Int],
                               handle: VaultHandle, beforePublish: @Sendable () throws -> Void) throws -> OpenedVault {
        try check(handle)
        if file.isLegacy {
            return try installBackup(file.legacyBytes(), id: file.id, words: words,
                                     pattern: pattern, handle: handle, beforePublish: beforePublish)
        }
        let reader = try file.reader(words: words) { try check(handle) }
        var originals: [Int: ResourceInput] = [:]
        for (id, length) in reader.lengths {
            originals[id] = .chunks(length) { try reader.read(id, offset: $0, count: $1) }
        }
        return try enroll(pattern: pattern, words: words, catalog: reader.catalog, handle: handle,
                          restoring: originals, beforePublish: beforePublish)
    }

    private func installBackup(_ encrypted: Data, id: UUID, words: String, pattern: [Int],
                               handle: VaultHandle, beforePublish: @Sendable () throws -> Void) throws -> OpenedVault {
        try check(handle)
        let contents = try BackupArchive.open(encrypted, id: id, words: words)
        try check(handle)
        return try enroll(pattern: pattern, words: words, catalog: contents.catalog, handle: handle,
                          restoring: contents.originals.mapValues(ResourceInput.legacy), beforePublish: beforePublish)
    }

    private func enroll(pattern: [Int], words: String, catalog: Data?, handle: VaultHandle,
                        vaultID: UUID? = nil, restoring: [Int: ResourceInput]? = nil,
                        beforePublish: @Sendable () throws -> Void = {}) throws -> OpenedVault {
        try perform {
            try check(handle)
            let keys: Data
            var slot: Slot
            var snapshot: Snapshot
            let recoveryKey: SymmetricKey
            if let catalog {
                guard try match(.words(words), handle: handle) == nil else { throw StoreError.duplicateWords }
                slot = try Slot()
                keys = try VaultCrypto.random(64)
                snapshot = Snapshot(catalog: catalog)
                recoveryKey = try VaultCrypto.recoveryKey(words, salt: slot.recoverySalt)
            } else {
                let found = try recoveryMatch(words, vaultID: vaultID, handle: handle)
                slot = found.slot
                keys = found.keys
                snapshot = try slot.snapshot(using: found.master)
                recoveryKey = found.derived
            }
            try check(handle)
            // Only a verified recovery can enroll a missing salt over existing slots.
            let deviceSalt = try salt.read(allowEnrollment: catalog == nil || files.ids().isEmpty)
            let patternKey = try VaultCrypto.patternKey(pattern, salt: deviceSalt)
            guard try match(.pattern(patternKey), handle: handle) == nil else { throw StoreError.duplicatePattern }
            if let restoring {
                try files.beginRestore(slot.id)
                for (id, input) in restoring {
                    try check(handle)
                    snapshot.objects[id] = try files.stage(vault: slot.id, id: id, input: input) {
                        try check(handle)
                    }
                }
            } else {
                try prepare(&snapshot, vault: slot.id, handle: handle)
            }
            try slot.wrap(keys, patternKey: patternKey, recoveryKey: catalog == nil ? nil : recoveryKey)
            let master = SymmetricKey(data: keys.prefix(32))
            try commit(slot, snapshot, master, handle, creating: catalog != nil) { staged in
                guard try staged.unwrap(patternKey, byWords: false) == keys,
                      try staged.unwrap(recoveryKey, byWords: true) == keys else { throw StoreError.corrupt }
                try beforePublish()
            }
            if restoring != nil { try? files.endRestore(slot.id) }
            return snapshot.opened(handle)
        }
    }

    nonisolated(nonsending) func unlock(pattern: [Int]) async throws -> OpenedVault {
        try await authenticate(pattern, handle: begin())
    }

    private func authenticate(_ pattern: [Int], handle: VaultHandle) throws -> OpenedVault {
        try perform {
            try check(handle)
            guard try !files.ids(allowDamagedSiblings: true).isEmpty else { throw StoreError.noMatch }
            let key = try VaultCrypto.patternKey(pattern, salt: salt.read(allowEnrollment: false))
            guard let found = try match(.pattern(key), handle: handle, reading: true) else { throw StoreError.noMatch }
            var snapshot = try found.slot.snapshot(using: found.master)
            let migrating = snapshot.legacy != nil
            try prepare(&snapshot, vault: found.slot.id, handle: handle)
            if migrating {
                try commit(found.slot, snapshot, found.master, handle) { _ in }
            } else {
                // Older installations have no mirror. A lack of space must not block access.
                do { try ensureMirror(found.slot, handle: handle) }
                catch { noteMissingMirror(handle, true) }
                try activate(found.slot, found.master, snapshot, handle) {}
            }
            return snapshot.opened(handle)
        }
    }

    // Settings can only change the selected vault. Lock-screen recovery has no selection.
    private func recoveryMatch(_ words: String, vaultID: UUID?, handle: VaultHandle) throws -> Match {
        guard let found = try match(.words(words), handle: handle),
              vaultID == nil || vaultID == found.slot.id else { throw StoreError.noMatch }
        return found
    }

    func verifyRecovery(words: String, vaultID: UUID? = nil) throws {
        try perform {
            let handle = state.withLock { $0.handle }
            let found = try recoveryMatch(words, vaultID: vaultID, handle: handle)
            _ = try found.slot.snapshot(using: found.master)
            try check(handle)
        }
    }

    // The words must open this exact, still-current vault. A sibling's words cannot authorize export.
    func encryptedBackup(handle: VaultHandle, id: UUID, words: String) throws -> BackupFile {
        try perform {
            let session = try current(handle)
            let slot = try catalogForReading(session)
            let phraseKey = try VaultCrypto.recoveryKey(words, salt: slot.recoverySalt)
            guard let keys = try slot.unwrap(phraseKey, byWords: true),
                  SymmetricKey(data: keys.prefix(32)) == session.master else { throw BackupError.wrongWords }
            try check(handle)
            let snapshot = try slot.snapshot(using: session.master)
            let catalog = try BackupContents.portableCatalog(snapshot.catalog, resources: Set(snapshot.objects.keys))
            let plan = try StreamingBackup.Plan(catalog: catalog, lengths: snapshot.objects.mapValues(\.length))
            let lengths = plan.lengths
            let bytes = plan.catalog
            for (item, object) in snapshot.objects where object.length == 0 && lengths[item] != nil {
                _ = try object.read(from: files.object(session.id, object.revision), vault: session.id,
                                    id: item, range: 0..<0) { try check(handle) }
            }
            let backup = try BackupFile(id: id)
            try StreamingBackup.write(to: backup.url, id: id, words: words, catalog: bytes,
                                      lengths: lengths, check: { try check(handle) }) { item, range in
                guard let object = snapshot.objects[item] else { throw StoreError.corrupt }
                return try object.read(from: files.object(session.id, object.revision), vault: session.id,
                                       id: item, range: range) { try check(handle) }
            }
            let reader = try backup.reader(words: words) { try check(handle) }
            guard reader.catalog == bytes, reader.lengths == lengths else { throw BackupError.damaged }
            try reader.verify { try check(handle) }
            return backup
        }
    }

    private func prepare(_ snapshot: inout Snapshot, vault: UUID, handle: VaultHandle) throws {
        try check(handle)
        try files.reconcile(vault, references: snapshot.revisions)
        if let legacy = snapshot.legacy {
            for (id, bytes) in legacy {
                try check(handle)
                snapshot.objects[id] = try files.stage(vault: vault, id: id, input: .legacy(bytes)) {
                    try check(handle)
                }
            }
            snapshot.legacy = nil
        }
    }

    private func current(_ handle: VaultHandle) throws -> Session {
        try state.withLock {
            guard !Task.isCancelled, $0.handle == handle, let session = $0.session else {
                throw StoreError.locked
            }
            return session
        }
    }

    func canSaveThumbnails(handle: VaultHandle) -> Bool {
        isCurrent(handle) && currentVaultID != nil && previews.canWrite
    }

    func savedThumbnail(handle: VaultHandle, id: Int, revision: UUID) -> Data? {
        guard let session = try? current(handle), !session.rescue, let object = session.objects[id],
              object.revision == revision else { return nil }
        return try? previews.read(session.id, id: id, object: object)
    }

    func saveThumbnail(_ bytes: Data, handle: VaultHandle, id: Int, revision: UUID) {
        guard let session = try? current(handle), !session.rescue, let object = session.objects[id],
              object.revision == revision else { return }
        // Serialize with purge. A late worker must never recreate a deleted revision.
        try? files.exclusive {
            guard FileManager.default.fileExists(atPath: files.object(session.id, revision).path) else { return }
            try check(handle)
            try previews.write(bytes, vault: session.id, id: id, object: object)
        }
    }

    func read(handle: VaultHandle, id: Int, range: Range<UInt64>) async throws -> Data {
        try check(handle)
        if let archive = state.withLock({ $0.handle == handle ? $0.archive : nil }) {
            let data = try await archive.read(id, range: range)
            try check(handle)
            return data
        }
        return try perform {
            let session = try current(handle)
            _ = try catalogForReading(session)
            guard let object = session.objects[id] else { throw StoreError.corrupt }
            return try object.read(from: files.object(session.id, object.revision), vault: session.id,
                                   id: id, range: range) { try check(handle) }
        }
    }

    // Read each authenticated chunk once. A missing or damaged file doesn't strand its siblings.
    func checkOriginals(handle: VaultHandle) throws -> Set<Int> {
        try perform {
            let session = try current(handle)
            _ = try catalogForReading(session)
            var damaged = Set<Int>()
            for (id, object) in session.objects {
                try check(handle)
                let url = files.object(session.id, object.revision)
                do {
                    var start: UInt64 = 0
                    repeat {
                        let end = min(start + UInt64(StreamResource.chunkSize), object.length)
                        try autoreleasepool {
                            _ = try object.read(from: url, vault: session.id, id: id, range: start..<end) {
                                try check(handle)
                            }
                        }
                        start = end
                    } while start < object.length
                } catch StoreError.corrupt {
                    damaged.insert(id)
                } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
                    damaged.insert(id)
                }
            }
            try check(handle)
            if session.rescue { return damaged }
            for id in damaged {
                if let object = session.objects[id] { previews.remove(session.id, object.revision) }
            }
            return damaged
        }
    }

    func purge(handle: VaultHandle, items: Set<Int>,
               beforePublish: @Sendable () throws -> Void = {}) throws -> OpenedVault {
        try perform {
            let session = try current(handle)
            guard !session.rescue else { throw StoreError.locked }
            let slot = try load(session.id)
            guard slot.digest == session.digest else { throw StoreError.locked }
            let previous = try slot.snapshot(using: session.master)
            var catalog = try PropertyListDecoder().decode(LibraryCatalog.self, from: previous.catalog)
            try catalog.validate(resourceIDs: Set(previous.objects.keys))
            let removed = try catalog.purge(items)
            let objects = previous.objects.filter { !removed.contains($0.key) }
            try catalog.validate(resourceIDs: Set(objects.keys))
            let next = Snapshot(catalog: try PropertyListEncoder().encode(catalog), objects: objects)
            try check(handle)
            try files.reconcile(slot.id, references: previous.revisions)
            // Evict before publication so a crash just after the rename cannot strand previews.
            let discarded = previous.revisions.subtracting(next.revisions)
            for revision in discarded { previews.remove(slot.id, revision) }
            try files.markForRemoval(slot.id, revisions: discarded) {
                try check(handle)
            }
            try commit(slot, next, session.master, handle) { _ in try beforePublish() }
            return next.opened(handle)
        }
    }

    enum WriteStep: Sendable { case chunk, resourceVerified, catalogVerified }

    @discardableResult
    func save(handle: VaultHandle, catalog: Data, adding: [Int: URL] = [:], staged: [Int: MediaSource] = [:],
              progress: @Sendable (WriteStep) throws -> Void = { _ in }) throws -> [Int: UInt64] {
        try perform {
            let session = try current(handle)
            guard !session.rescue else { throw StoreError.locked }
            let slot = try load(session.id)
            guard slot.digest == session.digest else { throw StoreError.corrupt }
            guard catalog.count <= LibraryCatalog.catalogLimit,
                  session.objects.count + adding.count + staged.count <= LibraryCatalog.resourceLimit
            else { throw StoreError.tooLarge }
            // Review files already occupy their space. Allow for directory entries and
            // pending markers, the replacement catalog and any bundled sample copies.
            if (!staged.isEmpty || !adding.isEmpty), let available = importSpace.available(files.root) {
                let count = session.objects.count + adding.count + staged.count
                var required = ImportSpace.slotBytes(catalogSize: catalog.count, resources: count)
                required += UInt64(staged.count) * 1024
                for url in adding.values {
                    guard url.isFileURL else { throw StoreError.corrupt }
                    if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                        required += try ImportSpace.fileBytes(UInt64(size))
                    }
                }
                guard available >= required else { throw InsufficientImportSpace() }
            }
            var next = Snapshot(catalog: catalog, objects: session.objects)
            try prepare(&next, vault: session.id, handle: handle)
            for (id, source) in staged {
                try check(handle)
                guard next.objects[id] == nil else { throw StoreError.corrupt }
                try source.validateDestination(handle: handle, vault: slot.id, id: id)
                try files.adopt(source, vault: slot.id, id: id) {
                    try progress(.chunk)
                    try check(handle)
                }
                next.objects[id] = source.object
                try progress(.resourceVerified)
            }
            for id in adding.keys.sorted() {
                try check(handle)
                guard let url = adding[id], url.isFileURL, next.objects[id] == nil else {
                    throw StoreError.corrupt
                }
                let input = try FileHandle(forReadingFrom: url)
                defer { try? input.close() }
                next.objects[id] = try files.stage(vault: slot.id, id: id, input: .file(input)) {
                    try progress(.chunk)
                    try check(handle)
                }
                try progress(.resourceVerified)
            }
            try commit(slot, next, session.master, handle) { _ in try progress(.catalogVerified) }
            // Crash before this unlink is safe. TransferFolder also cleans up on relaunch.
            for source in staged.values { _ = unlink(source.stagedURL.path) }
            return next.objects.mapValues(\.length)
        }
    }

    private func commit(_ slot: Slot, _ snapshot: Snapshot, _ master: SymmetricKey,
                        _ handle: VaultHandle, creating: Bool = false, verify: (Slot) throws -> Void) throws {
        let bytes = try slot.encode(snapshot, using: master)
        try check(handle)
        let temp = try files.newStage(bytes)
        // Do not leave old file keys in a canceled update when a purge follows
        // without another unlock. Interrupted restores use the restore journal.
        defer { if !creating { _ = unlink(temp.path) } }
        let staged = try Slot(at: temp, id: slot.id)
        guard staged.digest == bytes.suffix(32), try staged.snapshot(using: master) == snapshot else {
            throw StoreError.corrupt
        }
        try verify(staged)
        try check(handle)
        let pair = try files.prepareMirror(bytes)
        defer { pair.discard() }
        let target = files.slot(slot.id)
        try activate(staged, master, snapshot, handle) {
            // Retire the old keys before publication, including on purge and pattern changes.
            // A crash in the gap leaves one authoritative, authenticated primary.
            if !creating { try files.retireMirror(slot.id) }
            let result = creating ? renamex_np(temp.path, target.path, UInt32(RENAME_EXCL))
                                  : rename(temp.path, target.path)
            guard result == 0 else { throw StoreError.unavailable }
        }
        // A failed companion rename cannot unpublish or roll back the primary.
        do {
            try files.installMirror(pair, for: slot.id)
            noteMissingMirror(handle, false)
        } catch { noteMissingMirror(handle, true) }
        // Publication succeeded. If cleanup is interrupted the next authenticated open retries it.
        try? files.reconcile(slot.id, references: snapshot.revisions)
    }

    // The last generation check and same-directory rename linearize with synchronous lock().
    private func activate(_ slot: Slot, _ master: SymmetricKey, _ snapshot: Snapshot, _ handle: VaultHandle, rescue: Bool = false,
                          publish: @Sendable () throws -> Void) throws {
        try state.withLock {
            guard !Task.isCancelled, $0.handle == handle else { throw StoreError.locked }
            try publish()
            $0.session = Session(id: slot.id, master: master, digest: slot.digest, objects: snapshot.objects, rescue: rescue)
        }
    }
}
