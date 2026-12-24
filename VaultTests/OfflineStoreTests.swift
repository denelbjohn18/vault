import CryptoKit
import Foundation
import Security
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
        try? FileManager.default.removeItem(at: root)
    }

    private func files() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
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
        let resources = [1: original, 2: Data(), 3: Data([255]), 4: Data(repeating: 7, count: 1_048_577)]
        try await first.save(handle: opened.handle, catalog: catalog, resources: resources)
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
        #expect(reopened.catalog == catalog && reopened.resources == resources)
        next.lock()
        await #expect(throws: StoreError.noMatch) { try await next.verifyRecovery(words: self.otherWords) }
        try await next.verifyRecovery(words: words.uppercased())
        #expect(try Data(contentsOf: slot) == bytes)
        let recovered = try await next.recover(words: "  " + words + "\n", newPattern: alternate)
        #expect(recovered.resources == resources)
        next.lock()
        await #expect(throws: StoreError.noMatch) { try await next.unlock(pattern: self.pattern) }
        let final = try await launch().unlock(pattern: alternate)
        #expect(final.catalog == catalog && final.resources == resources)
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
            try await store.save(handle: first.handle, catalog: Data(), resources: [:])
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
            try await store.save(handle: opened.handle, catalog: self.catalog,
                                 resources: [1: Data(repeating: 1, count: 16 * 1024 * 1024)])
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
        try await store.save(handle: opened.handle, catalog: catalog, resources: [1: Data([1])])
        try original.write(to: file)
        await #expect(throws: StoreError.corrupt) {
            try await store.save(handle: opened.handle, catalog: Data(), resources: [:])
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
}
