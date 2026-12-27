import Foundation
import Testing
@testable import Vault

@MainActor
struct CatalogRescueTests {
    let install = BackupRestoreTests.Installation()
    let pattern = [0, 1, 2, 3, 4, 9, 14, 19]
    let next = [20, 21, 22, 23, 24, 19, 14, 9]
    let words = "one two three four five six seven eight nine"
    let other = "nine eight seven six five four three two one"
    var files: StorageFiles { StorageFiles(root: install.root) }

    func create(_ store: OfflineStore) async throws -> SampleLibrary {
        let opened = try await store.create(pattern: pattern, words: words,
                                            catalog: PropertyListEncoder().encode(LibraryCatalog()))
        let library = try SampleLibrary(store: store, opened: opened)
        try await library.add([1, 2], to: nil)
        return library
    }

    @Test func independentCopyRescuesDamageWithoutChangingLocalFiles() async throws {
        defer { install.cleanup() }
        let store = install.launch()
        let original = try await create(store)
        let bytes = try await original.original(1)
        let id = try #require(store.currentVaultID)
        let mirror = try Data(contentsOf: files.mirror(id))
        #expect(try Data(contentsOf: files.slot(id)) == mirror)
        #expect(mirror.range(of: bytes) == nil && mirror.range(of: Data(words.utf8)) == nil)
        store.lock()
        try Data([1, 2]).write(to: files.slot(id))
        #expect(try Data(contentsOf: files.mirror(id)) == mirror)
        await #expect(throws: StoreError.corrupt) { try await store.unlock(pattern: self.pattern) }
        let before = try install.files()
        await #expect(throws: StoreError.noMatch) { try await store.rescue(words: self.other) }
        let opened = try await store.rescue(words: words)
        let copy = try SampleLibrary(store: store, opened: opened)
        #expect(copy.isRescue && copy.isUnlocked)
        #expect(try await copy.original(1) == bytes)
        #expect(throws: StoreError.locked) { try copy.reserveImport() }
        await #expect(throws: StoreError.locked) { try await copy.moveToTrash([1]) }
        await #expect(throws: StoreError.locked) { try await store.purge(handle: opened.handle, items: [1]) }
        let archive = try await copy.makeBackup(words: words)
        try await archive.verify(words: words)
        #expect(try install.files() == before)
        store.lock()
        await #expect(throws: StoreError.locked) { try await store.read(handle: opened.handle, id: 1, range: 0..<1) }
        try FileManager.default.removeItem(at: files.slot(id))
        let recovered = try await install.launch().rescue(words: words)
        #expect(recovered.lengths == opened.lengths)
    }

    @Test func purgeAndResetNeverFallBackToOldCredentialsOrDeletedFiles() async throws {
        defer { install.cleanup() }
        let store = install.launch()
        let library = try await create(store)
        let id = try #require(store.currentVaultID)
        try await library.moveToTrash([1])
        let previous = try Data(contentsOf: files.mirror(id))
        await #expect(throws: StoreError.locked) {
            let opened = try await store.unlock(pattern: self.pattern)
            _ = try await store.purge(handle: opened.handle, items: [1]) { store.lock() }
        }
        #expect(try Data(contentsOf: files.mirror(id)) == previous)
        let valid = try SampleLibrary(store: store, opened: await store.unlock(pattern: pattern))
        try await valid.deletePermanently([1])
        #expect(try Data(contentsOf: files.mirror(id)) != previous)
        _ = try await store.recover(words: words, newPattern: next)
        let current = try Data(contentsOf: files.slot(id))
        #expect(try Data(contentsOf: files.mirror(id)) == current)
        await #expect(throws: StoreError.noMatch) { try await store.unlock(pattern: self.pattern) }
        let rescue = try await store.rescue(words: words)
        #expect(Set(rescue.lengths.keys) == [2])
        // A stale copy cannot be used with the new receipt, even if the primary is gone.
        try previous.write(to: files.mirror(id))
        try FileManager.default.removeItem(at: files.slot(id))
        await #expect(throws: StoreError.noMatch) { try await store.rescue(words: self.words) }
    }

    @Test(arguments: [true, false])
    func unreadableCompanionNeverOverwritesHealthyPrimary(damageReceipt: Bool) async throws {
        defer { install.cleanup() }
        let store = install.launch()
        let lib = try await create(store)
        let id = try #require(store.currentVaultID)
        let data = try Data(contentsOf: files.slot(id))
        store.lock()
        let broken = damageReceipt ? files.receipt(id) : files.mirror(id)
        try FileManager.default.removeItem(at: broken)
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: false)
        let readOnly = try await store.rescue(words: words)
        #expect(readOnly.isRescue && readOnly.lengths == lib.lengths)
        let reopened = try await store.unlock(pattern: pattern)
        #expect(reopened.lengths == lib.lengths)
        #expect(store.needsBackup(reopened.handle))
        #expect(try Data(contentsOf: files.slot(id)) == data)
        try FileManager.default.removeItem(at: broken)
        let retried = try await store.unlock(pattern: pattern)
        #expect(!store.needsBackup(retried.handle))
        #expect(try Data(contentsOf: files.mirror(id)) == data)
    }

    @Test func oldStoreAndInterruptedCompanionPublicationRecoverOnUnlock() async throws {
        defer { install.cleanup() }
        let store = install.launch()
        let library = try await create(store)
        let id = try #require(store.currentVaultID)
        let primary = try Data(contentsOf: files.slot(id))
        for removeCopy in [true, false] {
            store.lock()
            if removeCopy { try files.retireMirror(id) }
            else { try FileManager.default.removeItem(at: files.receipt(id)) }
            // Read-only rescue can also use a valid primary before the copy is rebuilt.
            let readOnly = try await store.rescue(words: words)
            #expect(readOnly.isRescue && readOnly.lengths == library.lengths)
            let reopened = try await store.unlock(pattern: pattern)
            #expect(reopened.lengths == library.lengths)
            #expect(try Data(contentsOf: files.slot(id)) == primary)
            #expect(try Data(contentsOf: files.mirror(id)) == primary)
            #expect(try files.currentDigest(id) == Data(primary.suffix(32)))
        }
    }
}
