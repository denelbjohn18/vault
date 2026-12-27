import CryptoKit
import Foundation
import Security
import os
import Testing
@testable import Vault

struct OfflineStoreTests {
    private let pattern = [0, 1, 2, 3, 4, 9, 14, 19]
    private let alternate = [20, 21, 22, 23, 24, 19, 14, 9]
    private let words = "café two three four five six seven eight nine"
    private let otherWords = "one two three four five six seven eight nine"
    private let catalog = Data("sealed name, date, albums and locations".utf8)
    private let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let service = "VaultTests." + UUID().uuidString

    private func launch() -> OfflineStore {
        OfflineStore(root: root, service: service)
    }

    @discardableResult private func removeTestSalt() -> OSStatus {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                       kSecAttrService as String: service] as CFDictionary)
    }

    private func cleanup() {
        removeTestSalt()
        try? FileManager.default.removeItem(at: sources)
        try? FileManager.default.removeItem(at: root)
    }

    private func files() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { UUID(uuidString: $0.lastPathComponent) != nil }
    }

    private var sources: URL { root.appendingPathExtension("sources") }

    private func inputs(_ resources: [Int: Data]) throws -> [Int: URL] {
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        return try resources.mapValues { data in
            let file = sources.appending(path: UUID().uuidString)
            try data.write(to: file)
            return file
        }
    }

    private func verify(_ resources: [Int: Data], in store: OfflineStore, using opened: OpenedVault) async throws {
        #expect(opened.lengths == resources.mapValues { UInt64($0.count) })
        for (id, bytes) in resources {
            var offset = 0
            repeat {
                let end = min(offset + StreamResource.chunkSize, bytes.count)
                let range = UInt64(offset)..<UInt64(end)
                let output = try await store.read(handle: opened.handle, id: id, range: range)
                #expect(output == bytes.subdata(in: offset..<end))
                offset = end
            } while offset < bytes.count
        }
    }

    @Test func credentialProfiles() throws {
        // Independent hashlib.pbkdf2_hmac fixtures for the versioned 5x5 bytes and NFC UTF-8.
        func hex(_ key: SymmetricKey) -> String {
            key.withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
        }
        let device = Data(0..<32)
        let patternKey = try VaultCrypto.patternKey(pattern, salt: device)
        #expect(hex(patternKey) == "c3db371f3651293d42cfec42c32368cf3559cab5859fdc0b0c1314e4b43e243e")
        let text = "  CAFE\u{301} TWO\nthree\tfour five   six seven eight nine "
        #expect(VaultCrypto.normalize(text) == words)
        let recovery = try VaultCrypto.recoveryKey(text, salt: device.prefix(16))
        #expect(hex(recovery) == "2db9491481d64d6c978df4fa9b5f462bfb7044859e012039d7e1666aae3ab803")
        for bad in [[0, 1, 2, 3, 4], pattern + [0], pattern + [-1], pattern + [25]] {
            #expect(throws: StoreError.invalidCredential) { try VaultCrypto.patternKey(bad, salt: device) }
        }
        #expect(throws: StoreError.invalidCredential) {
            try VaultCrypto.recoveryKey("short phrase", salt: device.prefix(16))
        }
    }

    @Test func restoresOriginalsAfterRelaunchAndPatternReplacement() async throws {
        defer { cleanup() }
        let first = launch()
        #expect(try await !first.hasVaults())
        let opened = try await first.create(pattern: pattern, words: words, catalog: Data())
        let original = Data("synthetic original marker".utf8)
        let size = StreamResource.chunkSize
        let resources = [1: original, 2: Data(), 3: Data([255]), 4: Data(repeating: 7, count: size + 1),
                         5: Data(repeating: 8, count: size), 6: Data(repeating: 9, count: size - 1)]
        try await first.save(handle: opened.handle, catalog: catalog, adding: inputs(resources))
        first.lock()
        let slot = try #require(files().first)
        #expect(UUID(uuidString: slot.lastPathComponent) != nil)
        #expect(try slot.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        let bytes = try Data(contentsOf: slot)
        for plaintext in [original, catalog, Data(words.utf8)] {
            #expect(bytes.range(of: plaintext) == nil)
        }
        let next = launch()
        #expect(try await next.hasVaults())
        let reopened = try await next.unlock(pattern: pattern)
        #expect(reopened.catalog == catalog)
        try await verify(resources, in: next, using: reopened)
        next.lock()
        await #expect(throws: StoreError.noMatch) { try await next.verifyRecovery(words: self.otherWords) }
        try await next.verifyRecovery(words: words.uppercased())
        #expect(try Data(contentsOf: slot) == bytes)
        let recovered = try await next.recover(words: "  " + words + "\n", newPattern: alternate)
        try await verify(resources, in: next, using: recovered)
        next.lock()
        await #expect(throws: StoreError.noMatch) { try await next.unlock(pattern: self.pattern) }
        let last = launch()
        let final = try await last.unlock(pattern: alternate)
        #expect(final.catalog == catalog)
        try await verify(resources, in: last, using: final)
    }

    @Test func isolatesVaultsAndRejectsUnknownOrDuplicateCredentials() async throws {
        defer { cleanup() }
        let store = launch()
        let first = try await store.create(pattern: pattern, words: words, catalog: catalog)
        await #expect(throws: StoreError.noMatch) { try await store.unlock(pattern: self.alternate) }
        #expect(!store.isCurrent(first.handle))
        #expect(try files().count == 1)
        await #expect(throws: StoreError.duplicatePattern) {
            try await store.create(pattern: self.pattern, words: self.otherWords, catalog: Data())
        }
        await #expect(throws: StoreError.duplicateWords) {
            try await store.create(pattern: self.alternate, words: self.words.uppercased(), catalog: Data())
        }
        let second = try await store.create(pattern: alternate, words: otherWords, catalog: Data())
        await #expect(throws: StoreError.locked) {
            try await store.save(handle: first.handle, catalog: Data())
        }
        #expect(store.isCurrent(second.handle))
        await #expect(throws: StoreError.duplicatePattern) {
            try await store.recover(words: self.words, newPattern: self.alternate)
        }
        #expect(try files().count == 2)
        #expect(try await store.unlock(pattern: pattern).catalog == catalog)
        #expect(try await store.unlock(pattern: alternate).catalog.isEmpty)
    }

    @Test func missingSaltRequiresVerifiedRecovery() async throws {
        defer { cleanup() }
        let store = launch()
        _ = try await store.create(pattern: pattern, words: words, catalog: catalog)
        let sibling = "three two one four five six seven eight nine"
        _ = try await store.create(pattern: Array(5...12), words: sibling, catalog: Data([2]))
        store.lock()
        var item: CFTypeRef?
        let query = [kSecClass as String: kSecClassGenericPassword,
                     kSecAttrService as String: service,
                     kSecReturnAttributes as String: true] as CFDictionary
        #expect(SecItemCopyMatching(query, &item) == errSecSuccess)
        let attributes = try #require(item as? [String: Any])
        let protection = attributes[kSecAttrAccessible as String] as? String
        #expect(protection == kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
        #expect(removeTestSalt() == errSecSuccess)
        await #expect(throws: StoreError.missingSalt) { try await store.unlock(pattern: self.pattern) }
        await #expect(throws: StoreError.missingSalt) {
            try await store.create(pattern: self.alternate, words: self.otherWords, catalog: Data())
        }
        await #expect(throws: StoreError.noMatch) {
            try await store.recover(words: self.otherWords, newPattern: self.alternate)
        }
        #expect(removeTestSalt() == errSecItemNotFound)
        _ = try await store.recover(words: words, newPattern: alternate)
        #expect(try await launch().unlock(pattern: alternate).catalog == catalog)
        try await launch().verifyRecovery(words: sibling)
        #expect(try files().count == 2)
    }

    @Test func lockDuringRecoveryAndOversizeSavePreserveOldGeneration() async throws {
        defer { cleanup() }
        let store = launch()
        let opened = try await store.create(pattern: pattern, words: words, catalog: catalog)
        let file = try #require(files().first)
        let before = try Data(contentsOf: file)
        await #expect(throws: StoreError.tooLarge) {
            try await store.save(handle: opened.handle, catalog: Data(repeating: 1, count: 16 * 1024 * 1024 + 1))
        }
        let inFlight = Task { try await store.recover(words: words, newPattern: alternate) }
        while store.isCurrent(opened.handle) { await Task.yield() }
        store.lock()
        await #expect(throws: StoreError.locked) { try await inFlight.value }
        #expect(try Data(contentsOf: file) == before)
        #expect(try await store.unlock(pattern: pattern).catalog == catalog)
    }

    @Test func damageAndUnexpectedReplacementAreNeverPublished() async throws {
        defer { cleanup() }
        let store = launch()
        let opened = try await store.create(pattern: pattern, words: words, catalog: catalog)
        let file = try #require(files().first)
        let original = try Data(contentsOf: file)
        try await store.save(handle: opened.handle, catalog: Data([1]))
        try original.write(to: file)
        await #expect(throws: StoreError.corrupt) {
            try await store.save(handle: opened.handle, catalog: Data())
        }
        var damaged = Data(original.dropLast(32))
        damaged[damaged.count - 1] ^= 1
        // A valid transport checksum is insufficient without an authenticated snapshot.
        damaged.append(contentsOf: SHA256.hash(data: damaged))
        try damaged.write(to: file)
        await #expect(throws: StoreError.corrupt) { try await store.unlock(pattern: self.pattern) }
        await #expect(throws: StoreError.corrupt) {
            try await store.recover(words: self.words, newPattern: self.alternate)
        }
        #expect(try Data(contentsOf: file) == damaged)
        try original.prefix(20).write(to: file)
        await #expect(throws: StoreError.corrupt) { try await store.verifyRecovery(words: self.words) }
    }

    private func objects() throws -> [URL] {
        let slot = try #require(files().first)
        return try FileManager.default.contentsOfDirectory(at: slot.appendingPathExtension("objects"),
                                                            includingPropertiesForKeys: nil)
    }

    @Test func largeFileSupportsBoundedSeeksAndMetadataOnlyCommits() async throws {
        defer { cleanup() }
        let store = launch()
        let vault = try await store.create(pattern: pattern, words: words, catalog: Data())
        let source = try inputs([7: Data()])
        let url = try #require(source[7])
        let writer = try FileHandle(forWritingTo: url)
        defer { try? writer.close() }
        for byte in UInt8(0)..<32 {
            try writer.write(contentsOf: Data(repeating: byte, count: StreamResource.chunkSize))
        }
        try writer.close()
        let size = UInt64(StreamResource.chunkSize)
        let lengths = try await store.save(handle: vault.handle, catalog: catalog, adding: source)
        #expect(lengths[7] == size * 32)
        let blob = try #require(objects().first)
        #expect(try blob.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #if !targetEnvironment(simulator)
        let attributes = try FileManager.default.attributesOfItem(atPath: blob.path)
        #expect(attributes[.protectionKey] as? FileProtectionType == .complete)
        #endif
        let file = try FileHandle(forReadingFrom: blob)
        defer { try? file.close() }
        #expect(try file.seekToEnd() == 32 * (size + 16))
        let boundary = 17 * size
        let part = try await store.read(handle: vault.handle, id: 7, range: boundary-2..<boundary+3)
        #expect(part == Data([16, 16, 17, 17, 17]))
        let last = try await store.read(handle: vault.handle, id: 7, range: 31*size..<32*size)
        #expect(last == Data(repeating: 31, count: Int(size)))
        await #expect(throws: StoreError.tooLarge) {
            try await store.read(handle: vault.handle, id: 7, range: 0..<size+1)
        }
        await #expect(throws: StoreError.corrupt) {
            try await store.read(handle: vault.handle, id: 7, range: 32*size..<32*size+1)
        }
        #expect(throws: StoreError.tooLarge) { try StreamResource(length: StreamResource.maxLength + 1) }
        try FileManager.default.removeItem(at: url)
        try await store.save(handle: vault.handle, catalog: Data([3]))
        #expect(try objects() == [blob])
        store.lock()
        await #expect(throws: StoreError.locked) {
            try await store.read(handle: vault.handle, id: 7, range: 0..<1)
        }
        let reopened = try await store.unlock(pattern: pattern)
        #expect(reopened.catalog == Data([3]))
        #expect(try await store.read(handle: reopened.handle, id: 7, range: 0..<1) == Data([0]))
    }

    @Test func damagedOrSubstitutedObjectFailsOnlyAffectedReads() async throws {
        defer { cleanup() }
        let store = launch()
        let vault = try await store.create(pattern: pattern, words: words, catalog: catalog)
        let n = StreamResource.chunkSize
        let source = Data(repeating: 42, count: n) + Data(repeating: 65, count: n)
        try await store.save(handle: vault.handle, catalog: catalog, adding: inputs([1: source]))
        let blob = try #require(objects().first)
        let bytes = try Data(contentsOf: blob)
        #expect(bytes.range(of: source.prefix(48)) == nil)
        try await store.save(handle: vault.handle, catalog: catalog, adding: inputs([2: source]))
        let other = try #require(objects().first { $0 != blob })
        let frame = n + 16
        var flipped = bytes
        flipped[flipped.count - 1] ^= 1
        let split = UInt64(n)
        for invalid in [flipped, bytes.suffix(frame) + bytes.prefix(frame),
                        bytes.prefix(frame) + bytes.prefix(frame), Data(bytes.dropLast()), bytes + Data([0]),
                        try Data(contentsOf: other)] {
            try invalid.write(to: blob)
            await #expect(throws: StoreError.corrupt) {
                try await store.read(handle: vault.handle, id: 1, range: split-1..<split+1)
            }
        }
        try FileManager.default.removeItem(at: blob)
        await #expect(throws: StoreError.unavailable) {
            try await store.read(handle: vault.handle, id: 1, range: 0..<1)
        }
        #expect(try await store.read(handle: vault.handle, id: 2, range: 0..<1) == Data([42]))
    }

    @Test func interruptionsReconcileOnlyProvenUncommittedObjects() async throws {
        defer { cleanup() }
        let store = launch()
        let vault = try await store.create(pattern: pattern, words: words, catalog: catalog)
        try await store.save(handle: vault.handle, catalog: catalog, adding: inputs([1: Data([6])]))
        let slot = try #require(files().first)
        let old = try Data(contentsOf: slot)
        let live = try #require(objects().first)
        let unknown = live.deletingLastPathComponent().appending(path: UUID().uuidString)
        try Data([44]).write(to: unknown)
        let more = try inputs([2: Data(repeating: 7, count: StreamResource.chunkSize + 1)])
        var aborted = Set<URL>()
        for point in [OfflineStore.WriteStep.chunk, .resourceVerified, .catalogVerified] {
            let opened = try await store.unlock(pattern: pattern)
            let chunks = OSAllocatedUnfairLock(initialState: 0)
            await #expect(throws: StoreError.locked) {
                try await store.save(handle: opened.handle, catalog: Data([2]), adding: more) { step in
                    if step == point {
                        if step == .chunk && chunks.withLock({ $0 += 1; return $0 }) < 2 { return }
                        store.lock()
                    }
                }
            }
            #expect(try Data(contentsOf: slot) == old)
            let staged = try objects()
            let marker = try #require(staged.first { $0.pathExtension == "pending" })
            let partial = marker.deletingPathExtension()
            #expect(staged.contains(partial))
            #expect(aborted.insert(partial).inserted)
            let restarted = launch()
            #expect(try await restarted.hasVaults())
            #expect(try objects().contains(marker))
            let recovered = try await restarted.unlock(pattern: pattern)
            #expect(recovered.catalog == catalog)
            try await verify([1: Data([6])], in: restarted, using: recovered)
            #expect(try Set(objects()) == Set([live, unknown]))
            let entries = try FileManager.default.contentsOfDirectory(atPath: root.path)
            #expect(!entries.contains { $0.hasSuffix(".stage") })
        }
        // Process exit after publication but before marker retirement.
        try Data().write(to: live.appendingPathExtension("pending"))
        let resumed = try await store.unlock(pattern: pattern)
        #expect(try Set(objects()) == Set([live, unknown]))
        try await store.save(handle: resumed.handle, catalog: Data([2]), adding: more)
        let final = try objects()
        #expect(final.count == 3 && aborted.isDisjoint(with: final))
        #expect(try await store.read(handle: resumed.handle, id: 2, range: 0..<1) == Data([7]))
    }

    @Test func sourceChangedDuringImportAndConcurrentWriterPreserveGeneration() async throws {
        defer { cleanup() }
        let store = launch()
        let vault = try await store.create(pattern: pattern, words: words, catalog: catalog)
        let source = try inputs([1: Data(repeating: 1, count: StreamResource.chunkSize + 1)])
        let url = try #require(source[1])
        let checks = OSAllocatedUnfairLock(initialState: 0)
        let files = StorageFiles(root: root)
        await #expect(throws: StoreError.corrupt) {
            try await store.save(handle: vault.handle, catalog: Data(), adding: source) { point in
                guard point == .chunk, checks.withLock({ $0 += 1; return $0 }) == 2 else { return }
                #expect(throws: StoreError.unavailable) { try files.exclusive { try files.ids() } }
                let writer = try FileHandle(forWritingTo: url)
                defer { try? writer.close() }
                try writer.write(contentsOf: Data([5]))
            }
        }
        let reopened = try await launch().unlock(pattern: pattern)
        #expect(reopened.catalog == catalog && reopened.lengths.isEmpty)
        #expect(try objects().isEmpty)
    }

    @Test func missingCatalogCannotTriggerNewEnrollmentOrBlockHealthySibling() async throws {
        defer { cleanup() }
        let store = launch()
        let first = try await store.create(pattern: pattern, words: words, catalog: catalog)
        try await store.save(handle: first.handle, catalog: catalog, adding: inputs([1: Data([4])]))
        let slot = try #require(files().first)
        let original = try #require(objects().first)
        _ = try await store.create(pattern: alternate, words: otherWords, catalog: Data([1]))
        try FileManager.default.removeItem(at: slot)
        let next = launch()
        #expect(try await next.hasVaults())
        #expect(try await next.unlock(pattern: alternate).catalog == Data([1]))
        await #expect(throws: StoreError.corrupt) {
            try await next.create(pattern: self.pattern, words: self.words, catalog: Data())
        }
        try FileManager.default.removeItem(at: #require(files().first))
        await #expect(throws: StoreError.corrupt) { try await next.hasVaults() }
        #expect(FileManager.default.fileExists(atPath: original.path))
    }

    @Test func fullDiskErrorDoesNotPublishPartialBatch() async throws {
        defer { cleanup() }
        let store = launch()
        let opened = try await store.create(pattern: pattern, words: words, catalog: catalog)
        let inputs = try inputs([1: Data([1]), 2: Data([2])])
        await #expect(throws: StoreError.unavailable) {
            try await store.save(handle: opened.handle, catalog: Data([3]), adding: inputs) { step in
                if step == .resourceVerified { throw CocoaError(.fileWriteOutOfSpace) }
            }
        }
        let reopened = try await launch().unlock(pattern: pattern)
        #expect(reopened.catalog == catalog && reopened.lengths.isEmpty)
        #expect(try objects().isEmpty)
        for (id, source) in inputs { #expect(try Data(contentsOf: source) == Data([UInt8(id)])) }
    }

    @Test(arguments: [false, true])
    func olderSlotsPreserveEnvelopesAndBothAccessRoutes(streamed: Bool) async throws {
        defer { cleanup() }
        // The previous format was a single authenticated property list with inline payloads.
        struct Legacy: Encodable {
            let catalog: Data
            let resources: [Int: Data]
        }
        let resources = [1: Data([0]), 2: Data(repeating: 7, count: StreamResource.chunkSize + 3)]
        let id = UUID()
        let payload: Data
        if streamed {
            struct PriorSnapshot: Encodable {
                let catalog: Data
                let objects: [Int: StreamResource]
            }
            let files = StorageFiles(root: root)
            var objects: [Int: StreamResource] = [:]
            for (item, data) in resources {
                objects[item] = try files.stage(vault: id, id: item, input: .legacy(data), check: {})
            }
            let previous = PriorSnapshot(catalog: catalog, objects: objects)
            payload = try Data([0x56, 0x4c, 0x54, 2]) + PropertyListEncoder().encode(previous)
        } else {
            payload = try PropertyListEncoder().encode(Legacy(catalog: catalog, resources: resources))
        }
        let device = try InstallationSalt(service: service).read(allowEnrollment: true)
        let salt = try VaultCrypto.random(16)
        let keys = try VaultCrypto.random(64)
        let prefix = Data([1]) + Data(id.uuidString.utf8) + salt
        let first = try VaultCrypto.seal(keys, using: VaultCrypto.patternKey(pattern, salt: device),
                                        context: Data("pattern".utf8) + prefix)
        let second = try VaultCrypto.seal(keys, using: VaultCrypto.recoveryKey(words, salt: salt),
                                         context: Data("recovery".utf8) + prefix)
        let header = prefix + first + second
        let size = withUnsafeBytes(of: UInt32(payload.count + 60).bigEndian) { Data($0) }
        let encrypted = try VaultCrypto.seal(payload, using: SymmetricKey(data: keys.prefix(32)),
                                            context: Data("catalog".utf8) + header + size)
        var bytes = header + encrypted
        bytes.append(contentsOf: SHA256.hash(data: bytes))
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let slot = root.appending(path: id.uuidString)
        try bytes.write(to: slot)
        let store = launch()
        let rescued = try await store.rescue(words: words)
        #expect(rescued.isRescue && store.currentVaultID == nil)
        try await verify(resources, in: store, using: rescued)
        store.lock()
        #expect(!FileManager.default.fileExists(atPath: StorageFiles(root: root).mirror(id).path))
        try await store.verifyRecovery(words: words)
        #expect(try Data(contentsOf: slot) == bytes)
        let reopened = try await store.unlock(pattern: pattern)
        try await verify(resources, in: store, using: reopened)
        if streamed {
            #expect(try Data(contentsOf: slot) == bytes)
            await #expect(throws: StoreError.locked) {
                try await store.save(handle: reopened.handle, catalog: catalog) { step in
                    if step == .catalogVerified { store.lock() }
                }
            }
            #expect(try Data(contentsOf: slot) == bytes)
            let retry = try await store.unlock(pattern: pattern)
            try await store.save(handle: retry.handle, catalog: catalog)
        }
        let migrated = try Data(contentsOf: slot)
        #expect(migrated != bytes)
        #expect(migrated.starts(with: header) && migrated.count < 4096)
        let revisions = try Set(objects())
        #expect(revisions.count == 2)
        let recovered = try await store.recover(words: words, newPattern: alternate)
        try await verify(resources, in: store, using: recovered)
        #expect(try Set(objects()) == revisions)
    }
}
