import Foundation
import Testing
@testable import Vault

@MainActor
struct IndependentRecoveryTests {
    private let install = BackupRestoreTests.Installation()
    private let first = [0, 1, 2, 3, 4, 9, 14, 19]
    private let second = [20, 21, 22, 23, 24, 19, 14, 9]
    private let words = "one two three four five six seven eight nine"
    private let other = "nine eight seven six five four three two one"

    private func library(_ store: OfflineStore) async throws -> SampleLibrary {
        let opened = try await store.create(pattern: first, words: words,
                                            catalog: PropertyListEncoder().encode(LibraryCatalog()))
        return try SampleLibrary(store: store, opened: opened)
    }

    @Test func brokenSiblingDoesNotBlockHealthyLegacyStoreAndCannotAuthorizeWrites() async throws {
        defer { install.cleanup() }
        let store = install.launch()
        let files = StorageFiles(root: install.root)
        let healthy = try await library(store)
        try await healthy.add([2], to: nil)
        let expected = try await healthy.original(2)
        let id = try #require(store.currentVaultID)
        try files.retireMirror(id) // Simulate an existing catalog before its first upgrade.
        _ = try await store.create(pattern: second, words: other,
                                   catalog: PropertyListEncoder().encode(LibraryCatalog()))
        let sibling = try #require(store.currentVaultID)
        store.lock()
        try Data([0]).write(to: files.slot(sibling))
        try Data([0]).write(to: files.mirror(sibling))
        let before = try install.files()
        await #expect(throws: StoreError.corrupt) { try await store.recover(words: self.words, newPattern: self.second) }
        let defaults = try #require(UserDefaults(suiteName: install.service))
        defer { defaults.removePersistentDomain(forName: install.service) }
        let session = VaultSession(store: store, defaults: defaults)
        session.showRecovery()
        session.rescue(words)
        await session.operation?.value
        guard case .library(let recovered, _) = session.route else { Issue.record("Expected read-only access"); return }
        #expect(recovered.isRescue && !recovered.fromArchive)
        #expect(try await recovered.original(2) == expected)
        let backup = try await recovered.makeBackup(words: words)
        try await backup.verify(words: words)
        #expect(try install.files() == before)
        session.lock()
        #expect(!recovered.isUnlocked && recovered.samples.isEmpty)
    }

    @Test func backupRescueVerifiesAllBytesAndExportsWithoutEnrollment() async throws {
        defer { install.cleanup() }
        let store = install.launch()
        let local = try await library(store)
        let size = StreamResource.chunkSize
        let bytes = Data(repeating: 12, count: size) + Data([1, 2, 3])
        let staging = try MediaStaging(reservation: local.reserveImport())
        let input = try staging.copy(.legacy(bytes), metadata: .init(name: "Synthetic.bin", typeIdentifier: "public.data"))
        try await local.importMedia([input], to: nil)
        let backup = try await local.makeBackup(words: words)
        try await local.moveToTrash([13])
        try await local.deletePermanently([13])
        store.lock()
        let before = try install.files()
        await #expect(throws: StoreError.duplicateWords) {
            try await store.restore(backup, words: self.words, newPattern: self.second)
        }
        await #expect(throws: BackupError.wrongWords) { try await store.rescue(backup, words: self.other) }
        let defaults = try #require(UserDefaults(suiteName: install.service))
        defer { defaults.removePersistentDomain(forName: install.service) }
        let session = VaultSession(store: store, defaults: defaults)
        session.showRestore()
        let token = try #require(session.startImport())
        session.finishImport(token, result: .success([backup.url]))
        await session.operation?.value
        session.rescueBackup(words: words)
        await session.operation?.value
        guard case .library(let recovered, _) = session.route else { Issue.record("Expected read-only archive"); return }
        #expect(recovered.isRescue && recovered.fromArchive && recovered.isUnlocked)
        #expect(try await recovered.read(13, range: UInt64(size - 1)..<UInt64(size + 2)) == Data([12, 1, 2]))
        #expect(throws: StoreError.locked) { try recovered.reserveImport() }
        let review = ExportSession()
        review.review([13], originals: [:], in: recovered)
        let export = try await OriginalExport.prepare(review.files, library: recovered)
        defer { export.discard() }
        let file = try #require(export.urls.first)
        #expect(try Data(contentsOf: file) == bytes)
        session.lock()
        #expect(!recovered.isUnlocked && !review.files.contains(where: { $0.mayExport }))
        await #expect(throws: StoreError.locked) { try await recovered.read(13, range: 0..<1) }
        #expect(try install.files() == before)
        let clean = try await store.unlock(pattern: first)
        #expect(clean.lengths.isEmpty)
        store.lock()
        var damaged = try Data(contentsOf: backup.url)
        damaged[damaged.count - 1] ^= 1
        try damaged.write(to: backup.url)
        await #expect(throws: BackupError.damaged) { try await store.rescue(backup, words: self.words) }
        #expect(try install.files() == before)
    }

    @Test func encryptedSelectionCanRestoreAlongsideOriginalWithNewWords() async throws {
        defer { install.cleanup() }
        let store = install.launch()
        let local = try await library(store)
        try await local.add([1, 2], to: nil)
        let original = try await local.original(2)
        let backup = try await local.makeBackup(words: words)
        let source = try Data(contentsOf: backup.url)
        let before = try install.files()
        let defaults = try #require(UserDefaults(suiteName: install.service))
        defer { defaults.removePersistentDomain(forName: install.service) }
        let session = VaultSession(store: store, defaults: defaults)
        session.showRestore()
        let token = try #require(session.startImport())
        session.finishImport(token, result: .success([backup.url]))
        await session.operation?.value
        session.rescueBackup(words: words)
        await session.operation?.value
        guard case .library(let recovered, _) = session.route else { Issue.record("Expected archive"); return }
        await #expect(throws: BackupError.damaged) { try await recovered.copyFromArchive([99], words: self.other) }
        session.regenerate()
        session.saveRescueCopy([2], confirmation: words)
        #expect(session.operation == nil && session.preparedFile == nil && session.notice != nil)
        session.notice = nil
        let fresh = session.words
        session.saveRescueCopy([2], confirmation: fresh)
        await session.operation?.value
        let copy = try #require(session.preparedFile)
        await #expect(throws: BackupError.wrongWords) { try await copy.verify(words: self.words) }
        try await copy.verify(words: fresh)
        session.finishFileExport(copy.id, result: .success(copy.url))
        #expect(session.preparedFile == nil && session.words.isEmpty)
        session.lock()
        #expect(try Data(contentsOf: backup.url) == source)
        #expect(try install.files() == before)
        let separate = try await store.restore(copy, words: fresh, newPattern: second)
        let restored = try SampleLibrary(store: store, opened: separate)
        #expect(restored.samples == [2])
        #expect(try await restored.original(2) == original)
        let existing = try await store.unlock(pattern: first)
        #expect(Set(existing.lengths.keys) == [1, 2])
    }

    @Test func legacyArchiveRescueAndCancellationLeaveNoLocalStore() async throws {
        defer { install.cleanup() }
        let file = try BackupFile(id: UUID(), isLegacy: true)
        let url = try #require(Bundle.main.url(forResource: "fixture-1", withExtension: "png"))
        let bytes = try Data(contentsOf: url)
        let content = BackupContents(catalog: try PropertyListEncoder().encode(LibraryCatalog(samples: [1])),
                                     originals: [1: bytes])
        let envelope = try BackupArchive.seal(content, id: file.id, words: words)
        try (Data(file.id.uuidString.utf8) + envelope).write(to: file.url)
        let store = install.launch()
        let opened = try await store.rescue(file, words: words)
        let recovered = try SampleLibrary(store: store, opened: opened)
        #expect(try await recovered.original(1) == bytes)
        store.lock()
        let retry = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await store.rescue(file, words: words)
        }
        await #expect(throws: StoreError.locked) { try await retry.value }
        #expect(!FileManager.default.fileExists(atPath: install.root.path))
    }
}
