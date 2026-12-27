import Foundation
import UIKit
import Security
import Testing
@testable import Vault

struct BackupRestoreTests {
    private let id = UUID()
    private let words = "one two three four five six seven eight nine"
    private let otherWords = "zero two three four five six seven eight nine"
    private let pattern = [0, 1, 2, 3, 4, 9, 14, 19]
    private let replacement = [20, 21, 22, 23, 24, 19, 14, 9]
    private let catalog = LibraryCatalog(samples: [12, 2], favorites: [2],
                                         folders: ["Album": [2, 12], "Empty": []],
                                         hideFilenames: true, backupPreview: true)

    struct Installation {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let service = "BackupRestoreTests." + UUID().uuidString

        func launch() -> OfflineStore { OfflineStore(root: root, service: service) }

        func cleanup() {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                           kSecAttrService as String: service] as CFDictionary)
            try? FileManager.default.removeItem(at: root)
        }

        func files() throws -> [String: Data] {
            var files: [String: Data] = [:]
            for path in try FileManager.default.subpathsOfDirectory(atPath: root.path) {
                let url = root.appending(path: path)
                if try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                    files[path] = try Data(contentsOf: url)
                }
            }
            return files
        }
    }

    private let source = Installation()
    private let target = Installation()

    private func sample(_ id: Int) throws -> URL {
        try #require(Bundle.main.url(forResource: "fixture-\(id)", withExtension: "png"))
    }

    private func makeBackup() async throws -> BackupFile {
        let store = source.launch()
        let opened = try await store.create(pattern: pattern, words: words,
                                            catalog: PropertyListEncoder().encode(LibraryCatalog()))
        let originals = try Dictionary(uniqueKeysWithValues: catalog.samples.map { ($0, try sample($0)) })
        try await store.save(handle: opened.handle, catalog: PropertyListEncoder().encode(catalog), adding: originals)
        return try await store.encryptedBackup(handle: opened.handle, id: id, words: words)
    }

    @Test @MainActor func mixedSelectionSurvivesStreamingRestoreAndOriginalExport() async throws {
        defer { source.cleanup(); target.cleanup() }
        let input = try TransferFolder()
        let png = try Data(contentsOf: sample(10))
        var large = Data()
        for i in 0..<12 { large.append(Data(repeating: UInt8(i), count: StreamResource.chunkSize)) }
        large.append(Data("last bytes".utf8))
        let originals = [png, large, Data(), Data("second copy".utf8)]
        let names = ["Local photo.png", "Private document.bin", "Empty.dat", "Private document.bin"]
        var urls: [URL] = []
        for (index, name) in names.enumerated() {
            let folder = input.url.appending(path: String(index))
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(component: name)
            try originals[index].write(to: url)
            urls.append(url)
        }
        let store = source.launch()
        let initial = LibraryCatalog(folders: ["Trip": []])
        let opened = try await store.create(pattern: pattern, words: words, catalog: PropertyListEncoder().encode(initial))
        let library = try SampleLibrary(store: store, opened: opened)
        try await library.add([1], to: nil)
        let staged = try await MediaSelection.files(urls).prepare(limit: 4, reservation: library.reserveImport())
        try await library.importMedia(staged, to: "Trip")
        #expect(library.samples == [1, 13, 14, 15, 16])
        #expect(library.media[13]?.isImage == true)
        #expect(await library.change { $0.favorites = [14] })
        let expected = library.catalog
        for (index, url) in urls.enumerated() {
            #expect(try Data(contentsOf: url) == originals[index])
        }
        let archive = try await library.makeBackup(words: words)
        #expect(!archive.isLegacy)
        let bytes = try Data(contentsOf: archive.url)
        #expect(bytes.count > BackupArchive.fileSize)
        #expect(bytes.range(of: png) == nil && bytes.range(of: Data(names[1].utf8)) == nil)
        let file = try await BackupFile.read(archive.url)
        try await file.verify(words: words)
        store.lock()
        library.clear()
        source.cleanup()
        try FileManager.default.removeItem(at: input.url)

        let fresh = target.launch()
        _ = try await fresh.restore(file, words: words, newPattern: replacement)
        fresh.lock()
        let relaunched = target.launch()
        let restored = try SampleLibrary(store: relaunched, opened: await relaunched.unlock(pattern: replacement))
        #expect(restored.catalog == expected)
        #expect(restored.folders["Trip"] == [13, 14, 15, 16])
        let boundary = UInt64(StreamResource.chunkSize)
        let cross = try await restored.read(14, range: boundary-2..<boundary+2)
        #expect(cross == Data([0, 0, 1, 1]))
        #expect(restored.lengths[15] == 0)
        let review = ExportSession()
        review.review([13, 14, 15, 16], originals: [:], media: restored.media) { restored.isUnlocked }
        #expect(review.export == nil && review.files.count == 4)
        review.confirm(library: restored)
        await review.preparing?.value
        let result = try #require(review.export)
        #expect(Set(result.urls).count == 4)
        for (index, url) in result.urls.enumerated() {
            #expect(try Data(contentsOf: url) == originals[index])
        }
        review.cancel()
        #expect(result.urls.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
        relaunched.lock()
        await #expect(throws: StoreError.locked) { try await restored.read(14, range: 0..<1) }
    }

    @Test @MainActor func pairedPhotoAndNestedFoldersSurviveRestoreAsOneLibrary() async throws {
        defer { source.cleanup(); target.cleanup() }
        let store = source.launch()
        let initial = LibraryCatalog(folders: ["Trip": [], "Old/Title": []])
        let opened = try await store.create(pattern: pattern, words: words, catalog: PropertyListEncoder().encode(initial))
        let library = try SampleLibrary(store: store, opened: opened)
        let input = try TransferFolder()
        let root = input.url.appending(path: "Trip")
        let day = root.appending(path: "Day")
        try FileManager.default.createDirectory(at: day.appending(path: "Empty"), withIntermediateDirectories: true)
        let png = try Data(contentsOf: sample(5))
        let motion = Data(repeating: 42, count: StreamResource.chunkSize + 13)
        try png.write(to: day.appending(path: "Still.png"))
        try motion.write(to: root.appending(path: "Movie.mov"))
        let folder = try await FolderImport.prepare(root, limit: 2, reservation: library.reserveImport())
        try await library.importFolder(folder, to: nil)
        #expect(library.catalog.children(of: nil) == ["Old/Title", "Trip", "Trip (2)"])
        #expect(library.catalog.children(of: "Trip (2)") == ["Trip (2)/Day"])
        #expect(library.folders["Trip (2)/Day/Empty"] == [])
        #expect(library.folders["Trip"] == [])
        #expect(library.folders["Trip (2)/Day"] == [14])
        let another = try await FolderImport.prepare(root, limit: 2, reservation: library.reserveImport())
        try await library.importFolder(another, to: "Trip")
        #expect(library.catalog.children(of: "Trip") == ["Trip/Trip"])
        let paired = try await FolderImport.prepare(root, limit: 2, reservation: library.reserveImport())
        let pair = try paired.files[1].paired(with: paired.files[0])
        try await library.importMedia([pair], to: "Trip (2)/Day/Empty")
        let stillID = try #require(library.samples.last)
        let motionID = try #require(library.media[stillID]?.motionID)
        #expect(!library.samples.contains(motionID))
        #expect(library.lengths.count == 6 && library.samples.count == 5)
        #expect(await library.change { $0.favorites = [stillID] })
        let expected = library.catalog
        let file = try await library.makeBackup(words: words)
        store.lock()
        library.clear()
        source.cleanup()

        let fresh = target.launch()
        let restored = try SampleLibrary(store: fresh, opened: await fresh.restore(file, words: words, newPattern: replacement))
        #expect(restored.catalog == expected)
        #expect(restored.folders["Trip (2)/Day/Empty"] == [stillID])
        #expect(restored.favorites == [stillID])
        let review = ExportSession()
        review.review([stillID], originals: [:], media: restored.media, hide: true) { restored.isUnlocked }
        #expect(review.files.map(\.id) == [stillID, motionID])
        #expect(review.files.map(\.filename) == ["Item-\(stillID).png", "Item-\(motionID).mov"])
        let exported = try await OriginalExport.prepare(review.files, library: restored)
        defer { exported.discard() }
        #expect(try Data(contentsOf: exported.urls[0]) == png)
        #expect(try Data(contentsOf: exported.urls[1]) == motion)
    }

    @Test @MainActor func checkIsolatesDamageAndOffersOnlyAnIntactLivePhotoPart() async throws {
        defer { source.cleanup() }
        let store = source.launch()
        let opened = try await store.create(pattern: pattern, words: words, catalog: PropertyListEncoder().encode(LibraryCatalog()))
        let library = try SampleLibrary(store: store, opened: opened)
        let staging = try MediaStaging(reservation: library.reserveImport())
        let still = try staging.copy(.legacy(Data([10, 11])), metadata: .init(name: "Still.jpg", typeIdentifier: "public.jpeg"))
        let movie = try staging.copy(.legacy(Data([12])), metadata: .init(name: "Clip.mov", typeIdentifier: "com.apple.quicktime-movie"))
        try await library.importMedia([still.paired(with: movie)], to: nil)
        let saved = try source.files()
        let motion = try #require(saved.first { $0.value.count == 17 })
        let photo = try #require(saved.first { $0.value.count == 18 })
        try Data(count: 17).write(to: source.root.appending(path: motion.key))
        try await library.checkOriginals()
        #expect(library.unavailable == [14] && library.survivingPart(of: 13) == 13)
        let screen = ExportReview(ids: [13], library: library, lock: {}, close: {})
        #expect(screen.partialExportNotice?.contains("Only the still image") == true)
        let review = ExportSession()
        review.review([13], originals: [:], in: library)
        #expect(review.files.map(\.id) == [13])
        let exported = try await OriginalExport.prepare(review.files, library: library)
        defer { exported.discard() }
        #expect(try Data(contentsOf: exported.urls[0]) == Data([10, 11]))
        try await library.moveToTrash([13])
        #expect(library.trashDetail(13).contains("Still image remains"))
        #expect(library.permanentDeletionMessage(for: [13]).contains("restore"))
        #expect(screen.partialExportNotice == nil)
        try await library.restore([13])
        try FileManager.default.removeItem(at: source.root.appending(path: photo.key))
        try await library.checkOriginals()
        #expect(library.survivingPart(of: 13) == nil)
        #expect(library.trashDetail(13) == "Original unavailable")
        #expect(!library.permanentDeletionMessage(for: [13]).contains("remaining parts"))
        try motion.value.write(to: source.root.appending(path: motion.key))
        try await library.checkOriginals()
        #expect(library.survivingPart(of: 13) == 14)
        #expect(screen.partialExportNotice?.contains("recorded sound") == true)
        review.review([13], originals: [:], in: library)
        #expect(review.files.map(\.id) == [14])
        try await library.moveToTrash([13])
        #expect(library.trashDetail(13).contains("Motion video remains"))
        let warning = library.permanentDeletionMessage(for: [13])
        #expect(warning.contains("remaining parts") && warning.contains("Share"))
        #expect(!warning.contains("Clip.mov") && !warning.contains("Still.jpg"))
        review.review([13], originals: [:], in: library)
        #expect(review.files.isEmpty && review.outcome == .unavailable)
        #expect(library.survivingPart(of: 13) == nil)
        try await library.restore([13])
        review.review([13], originals: [:], in: library)
        #expect(review.files.map(\.id) == [14])
        let recovered = try await OriginalExport.prepare(review.files, library: library)
        defer { recovered.discard() }
        #expect(try Data(contentsOf: recovered.urls[0]) == Data([12]))
        store.lock()
        #expect(screen.partialExportNotice == nil && library.intactLivePhotoPart(of: 13) == nil)
        await #expect(throws: StoreError.locked) { try await library.checkOriginals() }
    }

    @Test @MainActor func pdfPreviewIsBoundedAndLeavesOriginalUntouched() async throws {
        defer { source.cleanup() }
        let store = source.launch()
        let opened = try await store.create(pattern: pattern, words: words, catalog: PropertyListEncoder().encode(LibraryCatalog()))
        let library = try SampleLibrary(store: store, opened: opened)
        let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 300, height: 600)).pdfData { renderer in
            renderer.beginPage()
            renderer.fill(CGRect(x: 15, y: 20, width: 40, height: 50))
        }
        let staging = try MediaStaging(reservation: library.reserveImport())
        let info = MediaMetadata(name: "Example.pdf", typeIdentifier: "com.adobe.pdf")
        let good = try staging.copy(.legacy(pdf), metadata: info)
        let bad = try staging.copy(.legacy(Data([1, 2])), metadata: info)
        try await library.importMedia([good, bad], to: nil)
        let image = try await PreviewDecoder.shared.preview(library: library, id: 13, length: good.length, viewing: true, pdf: true)
        #expect(image?.width == 768 && image?.height == 1536)
        let missing = try await PreviewDecoder.shared.preview(library: library, id: 14, length: 2, viewing: true, pdf: true)
        #expect(missing == nil)
        #expect(try await library.read(13, range: 0..<good.length) == pdf)
        store.lock()
        await #expect(throws: StoreError.locked) {
            try await PreviewDecoder.shared.preview(library: library, id: 13, length: good.length, viewing: true, pdf: true)
        }
    }

    @Test @MainActor func trashKeepsPairAndMembershipButLeavesNewBackups() async throws {
        defer { source.cleanup(); target.cleanup() }
        let store = source.launch()
        let empty = LibraryCatalog(folders: ["Trip": []])
        let opened = try await store.create(pattern: pattern, words: words, catalog: PropertyListEncoder().encode(empty))
        let library = try SampleLibrary(store: store, opened: opened)
        let staging = try MediaStaging(reservation: library.reserveImport())
        let still = try staging.copy(.legacy(Data([10, 11])), metadata: .init(name: "Private.jpg", typeIdentifier: "public.jpeg"))
        let movie = try staging.copy(.legacy(Data([12])), metadata: .init(name: "Motion.mov", typeIdentifier: "com.apple.quicktime-movie"))
        try await library.add([1, 2], to: "Trip")
        try await library.importMedia([still.paired(with: movie)], to: "Trip")
        #expect(library.remainingCapacity == 9_997)
        #expect(await library.change { $0.favorites = [2, 13] })
        let original = library.catalog
        let fullSize = try await StreamingBackup.estimatedSize(catalog: original, lengths: library.lengths)
        let older = try await library.makeBackup(words: words)
        #expect(try UInt64(Data(contentsOf: older.url).count) == fullSize)
        await #expect(throws: StoreError.corrupt) { try await library.moveToTrash([14]) }
        await #expect(throws: StoreError.corrupt) { try await library.deletePermanently([1]) }
        try await library.moveToTrash([2, 13])
        #expect(library.samples == [1] && library.favorites.isEmpty)
        #expect(library.size(of: [13]) == 3 && library.remainingCapacity == 9_997)
        let reducedSize = try await StreamingBackup.estimatedSize(catalog: library.catalog, lengths: library.lengths)
        let backup = try await library.makeBackup(words: words)
        #expect(reducedSize < fullSize)
        #expect(try UInt64(Data(contentsOf: backup.url).count) == reducedSize)
        let fresh = target.launch()
        let restored = try SampleLibrary(store: fresh, opened: await fresh.restore(backup, words: words, newPattern: replacement))
        #expect(restored.samples == [1] && restored.trash.isEmpty)
        #expect(restored.folders["Trip"] == [1] && restored.media.isEmpty && restored.favorites.isEmpty)
        #expect(Set(restored.lengths.keys) == [1])
        store.lock()
        library.clear()
        let next = try SampleLibrary(store: store, opened: await store.unlock(pattern: pattern))
        #expect(next.trash == [2, 13] && next.samples == [1])
        try await next.restore([2])
        try await next.restore([13])
        #expect(next.catalog == original)
        try await next.moveToTrash([2, 13])
        try await next.deletePermanently([13])
        #expect(next.remainingCapacity == 9_998 && next.trash == [2])
        #expect(next.media.isEmpty && next.folders["Trip"] == [1, 2])
        #expect(try source.files().keys.filter { $0.contains(".objects/") }.count == 2)
        try await next.restore([2])
        #expect(next.favorites == [2])
        let reader = try older.reader(words: words, check: {})
        #expect(try reader.read(14, offset: 0, count: 1) == Data([12]))
        // The independent backup survives. An old review must not retain readable bytes.
        #expect(throws: StoreError.locked) { try movie.read(offset: 0, count: 1) }
        #expect(!FileManager.default.fileExists(atPath: movie.stagedURL.path))
    }

    @Test @MainActor func interruptedPurgeKeepsOldCatalogAndReclaimsOnlyPublishedRemovals() async throws {
        defer { source.cleanup() }
        let store = source.launch()
        let empty = try PropertyListEncoder().encode(LibraryCatalog())
        let sibling = try await store.create(pattern: replacement, words: otherWords, catalog: empty)
        try await SampleLibrary(store: store, opened: sibling).add([1], to: nil)
        let originalSibling = try source.files()
        let opened = try await store.create(pattern: pattern, words: words, catalog: empty)
        let library = try SampleLibrary(store: store, opened: opened)
        try await library.add([1, 2], to: nil)
        try await library.moveToTrash([1, 2])
        let previous = try source.files()
        await #expect(throws: StoreError.locked) {
            try await store.purge(handle: opened.handle, items: [1, 2]) { store.lock() }
        }
        let pending = try source.files().keys.filter { $0.hasSuffix(".pending") }
        #expect(pending.count == 2)
        let next = try SampleLibrary(store: store, opened: await store.unlock(pattern: pattern))
        #expect(try source.files() == previous)
        try await next.deletePermanently([1])
        let saved = try source.files()
        let removed = try #require(previous.keys.first { saved[$0] == nil && $0.contains(".objects/") })
        // Replay an interruption after catalog replacement and before unlink.
        try previous[removed]?.write(to: source.root.appending(path: removed))
        try Data().write(to: source.root.appending(path: removed + ".pending"))
        store.lock()
        let reopened = try SampleLibrary(store: store, opened: await store.unlock(pattern: pattern))
        #expect(try source.files() == saved)
        #expect(reopened.trash == [2] && reopened.lengths[1] == nil)
        try await reopened.restore([2])
        #expect(try await reopened.original(2) == Data(contentsOf: sample(2)))
        let final = try source.files()
        for (name, bytes) in originalSibling { #expect(final[name] == bytes) }
        await #expect(throws: StoreError.locked) { try await next.restore([2]) }
    }

    @Test func tenThousandLivePhotosFitAndInvalidTrashIsRejected() throws {
        var catalog = LibraryCatalog(media: [:])
        for index in 0..<10_000 {
            let id = 13 + 2 * index
            catalog.samples.append(id)
            catalog.media?[id] = .init(name: "Still.jpg", typeIdentifier: "public.jpeg", motionID: id + 1)
            catalog.media?[id + 1] = .init(name: "Motion.mov", typeIdentifier: "com.apple.quicktime-movie")
        }
        let resources = Set(13...20_012)
        try catalog.validate(resourceIDs: resources)
        catalog.trash = [14]
        #expect(throws: StoreError.corrupt) { try catalog.validate(resourceIDs: resources) }
        catalog.trash = nil
        catalog.samples.append(1)
        #expect(throws: StoreError.tooLarge) { try catalog.validate(resourceIDs: resources.union([1])) }
    }

    @Test @MainActor func fullVaultRejectsOverflowAndRestoresEveryOriginal() async throws {
        defer { source.cleanup(); target.cleanup() }
        let store = source.launch()
        let initial = LibraryCatalog(folders: ["Practice": []], hideFilenames: true)
        let opened = try await store.create(pattern: pattern, words: words, catalog: PropertyListEncoder().encode(initial))
        let library = try SampleLibrary(store: store, opened: opened)
        let stage = try MediaStaging(reservation: library.reserveImport())
        #expect(LibraryCatalog.itemLimit == 10_000)
        let start = ContinuousClock.now
        let originals = (0..<LibraryCatalog.itemLimit).map { Data("File \($0)".utf8) }
        let files = try originals.enumerated().map { index, bytes in
            try stage.copy(.legacy(bytes), metadata: .init(name: "Entry-\(index).txt", typeIdentifier: "public.plain-text"))
        }
        try await library.importMedia(files, to: "Practice")
        try #require(library.lengths.count == LibraryCatalog.itemLimit)
        let imported = ContinuousClock.now
        print("Capacity import including staging: \(start.duration(to: imported))")
        let before = try source.files()
        await #expect(throws: StoreError.tooLarge) { try await library.importMedia([files[0]], to: nil) }
        #expect(try source.files() == before)
        let expected = library.catalog
        let saving = ContinuousClock.now
        let archive = try await library.makeBackup(words: words)
        let saved = ContinuousClock.now
        print("Capacity backup: \(saving.duration(to: saved))")
        store.lock()
        library.clear()

        let fresh = target.launch()
        let file = try await BackupFile.read(archive.url)
        _ = try await fresh.restore(file, words: words, newPattern: replacement)
        fresh.lock()
        let relaunched = target.launch()
        let unlocking = ContinuousClock.now
        print("Capacity restore: \(saved.duration(to: unlocking))")
        let restored = try SampleLibrary(store: relaunched, opened: await relaunched.unlock(pattern: replacement))
        let verified = ContinuousClock.now
        print("Capacity unlock: \(unlocking.duration(to: verified))")
        #expect(restored.catalog == expected)
        let ids = try #require(restored.folders["Practice"])
        try #require(ids.count == originals.count)
        for (id, original) in zip(ids, originals) {
            #expect(try await restored.read(id, range: 0..<UInt64(original.count)) == original)
        }
        print("Capacity all individual reads: \(verified.duration(to: .now))")
    }

    @Test @MainActor func invalidHierarchyAndOversizedPairsLeaveVaultIntact() async throws {
        defer { source.cleanup() }
        let store = source.launch()
        let initial = LibraryCatalog(folders: ["Old": []])
        let opened = try await store.create(pattern: pattern, words: words, catalog: PropertyListEncoder().encode(initial))
        let library = try SampleLibrary(store: store, opened: opened)
        let stage = try MediaStaging(reservation: library.reserveImport())
        let still = try stage.copy(.legacy(Data([1])), metadata: .init(name: "s.jpg", typeIdentifier: "public.jpeg"))
        let video = try stage.copy(.legacy(Data([2])), metadata: .init(name: "v.mov", typeIdentifier: "com.apple.quicktime-movie"))
        let pair = try still.paired(with: video)
        let before = try source.files()
        let bad = FolderImport(paths: ["Day", "Day/Missing/Child"], files: [still], parents: ["Day"])
        await #expect(throws: StoreError.corrupt) { try await library.importFolder(bad, to: "Old") }
        let oversized = Array(repeating: pair, count: LibraryCatalog.itemLimit + 1)
        await #expect(throws: StoreError.tooLarge) { try await library.importMedia(oversized, to: "Old") }
        #expect(try source.files() == before)
        #expect(library.catalog == initial)
        let empty = FolderImport(paths: ["Empty"], files: [], parents: [])
        try await library.importFolder(empty, to: "Old")
        #expect(library.catalog.children(of: "Old") == ["Old/Empty"])
        let marked = "Trip/A/\u{0301}Leaf"
        try await library.importFolder(FolderImport(paths: ["Trip", "Trip/A", marked], files: [], parents: []), to: nil)
        #expect(library.catalog.children(of: "Trip/A") == [marked])
    }

    @Test @MainActor func oldLocalFoldersRemainReadableAboveBackupLimits() async throws {
        defer { source.cleanup() }
        var folders = Dictionary(uniqueKeysWithValues: (0...256).map { ("Record \($0)", [Int]()) })
        folders[String(repeating: "z", count: 1025)] = []
        let catalog = LibraryCatalog(folders: folders)
        let data = try PropertyListEncoder().encode(catalog)
        let store = source.launch()
        _ = try await store.create(pattern: pattern, words: words, catalog: data)
        store.lock()
        let library = try SampleLibrary(store: store, opened: await store.unlock(pattern: pattern))
        #expect(library.catalog == catalog)
        #expect(throws: BackupError.tooLarge) { try BackupContents.portableCatalog(data, resources: []) }
    }

    @Test func rejectsMissingSharedOrVisibleMotionAndBrokenFolderLinks() throws {
        var catalog = LibraryCatalog(samples: [13], media: [
            13: .init(name: "still.jpg", typeIdentifier: "public.jpeg", motionID: 14),
            14: .init(name: "motion.mov", typeIdentifier: "com.apple.quicktime-movie")
        ])
        try catalog.validate(resourceIDs: [13, 14])
        #expect(throws: StoreError.corrupt) { try catalog.validate(resourceIDs: [13]) }
        catalog.samples.append(14)
        #expect(throws: StoreError.corrupt) { try catalog.validate(resourceIDs: [13, 14]) }
        catalog.samples = [13, 15]
        let copy = catalog.media?[13]
        catalog.media?[15] = copy
        #expect(throws: StoreError.corrupt) { try catalog.validate(resourceIDs: [13, 14, 15]) }
        catalog = LibraryCatalog(folders: ["A": [], "B": []], folderParents: ["A": "B", "B": "A"])
        #expect(throws: StoreError.corrupt) { try catalog.validate(resourceIDs: []) }
    }

    #if VAULT_LARGE_MEDIA_TESTS
    // Opt in on an unlocked test device with 8 GiB free. Cross the signed 32-bit file boundary.
    @Test @MainActor func largeOfflineRoundTrip() async throws {
        defer { source.cleanup(); target.cleanup() }
        let scratch = try TransferFolder()
        let free = try scratch.url.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity
        try #require((free ?? 0) >= 8 << 30)
        let file = scratch.url.appending(path: "Large.bin")
        let size = (2 << 30) + 37
        let chunk = StreamResource.chunkSize
        func block(_ offset: Int) -> Data {
            var bytes = Data(repeating: UInt8(truncatingIfNeeded: offset / chunk), count: min(chunk, size - offset))
            withUnsafeBytes(of: offset.bigEndian) { bytes.replaceSubrange(0..<$0.count, with: $0) }
            return bytes
        }
        try Data().write(to: file, options: [.completeFileProtection, .withoutOverwriting])
        let output = try FileHandle(forWritingTo: file)
        defer { try? output.close() }
        for offset in stride(from: 0, to: size, by: chunk) {
            try Task.checkCancellation()
            try autoreleasepool { try output.write(contentsOf: block(offset)) }
        }
        try output.close()
        let store = source.launch()
        let opened = try await store.create(pattern: pattern, words: words, catalog: PropertyListEncoder().encode(LibraryCatalog()))
        let library = try SampleLibrary(store: store, opened: opened)
        do {
            let staged = try await MediaSelection.files([file]).prepare(limit: 1, reservation: library.reserveImport())
            try await library.importMedia(staged, to: nil)
        }
        try FileManager.default.removeItem(at: file)
        let archive = try await library.makeBackup(words: words)
        store.lock()
        library.clear()
        source.cleanup()
        let input = try await BackupFile.read(archive.url)
        try FileManager.default.removeItem(at: archive.url)
        try await input.verify(words: words)
        let fresh = target.launch()
        _ = try await fresh.restore(input, words: words, newPattern: replacement)
        fresh.lock()
        let relaunched = target.launch()
        let restored = try SampleLibrary(store: relaunched, opened: await relaunched.unlock(pattern: replacement))
        try #require(restored.lengths[13] == UInt64(size))
        for offset in stride(from: 0, to: size, by: chunk) {
            let bytes = try await restored.read(13, range: UInt64(offset)..<UInt64(min(offset + chunk, size)))
            guard bytes == block(offset) else {
                Issue.record("Restored bytes differ at offset \(offset)")
                return
            }
        }
    }
    #endif

    @Test @MainActor func missingEmptyFilePreventsBackupAndPlaintextExport() async throws {
        defer { source.cleanup() }
        let input = try TransferFolder()
        let file = input.url.appending(path: "Empty.dat")
        try Data().write(to: file)
        let store = source.launch()
        let opened = try await store.create(pattern: pattern, words: words,
                                            catalog: PropertyListEncoder().encode(LibraryCatalog()))
        let library = try SampleLibrary(store: store, opened: opened)
        let sources = try await MediaSelection.files([file]).prepare(limit: 1, reservation: library.reserveImport())
        try await library.importMedia(sources, to: nil)
        let saved = try source.files()
        let empty = try #require(saved.keys.first { $0.contains(".objects/") && saved[$0]?.isEmpty == true })
        try FileManager.default.removeItem(at: source.root.appending(path: empty))
        try await library.checkOriginals()
        #expect(library.unavailable == [13] && library.hasUnavailablePart(13))
        await #expect(throws: StoreError.unavailable) { try await library.makeBackup(words: self.words) }
        let review = ExportSession()
        review.review([13], originals: [:], media: library.media) { library.isUnlocked }
        review.confirm(library: library)
        await review.preparing?.value
        #expect(review.export == nil && review.outcome == .failed)
        try await library.moveToTrash([13])
        let backup = try await library.makeBackup(words: words)
        #expect(try await backup.rehearse(words: words) == .empty)
        try await library.deletePermanently([13])
        #expect(library.lengths.isEmpty && library.unavailable.isEmpty)
    }

    @Test func freshInstallationReencryptsOriginalsAndResetsPreview() async throws {
        defer { source.cleanup(); target.cleanup() }
        let encrypted = try await makeBackup()
        let initial = try source.files()
        let sourceSalt = try InstallationSalt(service: source.service).read(allowEnrollment: false)
        source.cleanup()

        let store = target.launch()
        let restored = try await store.restore(encrypted, words: words.uppercased(), newPattern: replacement)
        #expect(store.isCurrent(restored.handle))
        let targetSalt = try InstallationSalt(service: target.service).read(allowEnrollment: false)
        #expect(sourceSalt != targetSalt)
        let installed = try target.files()
        #expect(installed.count == 5) // Slot, independent copy, receipt and two originals.
        #expect(installed.keys.filter { $0.hasSuffix(".mirror") }.count == 1)
        #expect(installed.keys.filter { $0.hasSuffix(".receipt") }.count == 1)
        #expect(Set(initial.keys).isDisjoint(with: installed.keys))
        #expect(Set(initial.values).isDisjoint(with: installed.values))
        store.lock()

        let relaunched = target.launch()
        await #expect(throws: StoreError.noMatch) { try await relaunched.unlock(pattern: self.pattern) }
        let opened = try await relaunched.unlock(pattern: replacement)
        var expected = catalog
        expected.backupPreview = false
        #expect(try PropertyListDecoder().decode(LibraryCatalog.self, from: opened.catalog) == expected)
        #expect(Set(opened.lengths.keys) == Set(catalog.samples))
        for item in catalog.samples {
            let bytes = try Data(contentsOf: sample(item))
            let length = try #require(opened.lengths[item])
            #expect(try await relaunched.read(handle: opened.handle, id: item, range: 0..<length) == bytes)
        }
        try await relaunched.verifyRecovery(words: words)
    }

    @Test func phaseFourFileStillRestoresOnFreshInstall() async throws {
        defer { target.cleanup() }
        let input = URL.temporaryDirectory.appending(path: "\(UUID()).vaultbackup")
        defer { try? FileManager.default.removeItem(at: input) }
        let originals = try Dictionary(uniqueKeysWithValues: catalog.samples.map { ($0, try Data(contentsOf: sample($0))) })
        let contents = BackupContents(catalog: try PropertyListEncoder().encode(catalog), originals: originals)
        let bytes = try BackupArchive.seal(contents, id: id, words: words)
        try (Data(id.uuidString.utf8) + bytes).write(to: input)
        let file = try await BackupFile.read(input)
        #expect(file.isLegacy)
        try await file.verify(words: words)
        let store = target.launch()
        let opened = try await store.restore(file, words: words, newPattern: replacement)
        for (item, original) in originals {
            #expect(try await store.read(handle: opened.handle, id: item, range: 0..<UInt64(original.count)) == original)
        }
    }

    @Test func backupRequiresTheOpenVaultAndItsOwnWords() async throws {
        defer { source.cleanup() }
        let store = source.launch()
        let empty = try PropertyListEncoder().encode(LibraryCatalog())
        _ = try await store.create(pattern: replacement, words: otherWords, catalog: empty)
        let owner = try await store.create(pattern: pattern, words: words, catalog: empty)
        await #expect(throws: BackupError.wrongWords) {
            try await store.encryptedBackup(handle: owner.handle, id: self.id, words: self.otherWords)
        }
        #expect(store.isCurrent(owner.handle))
        store.lock()
        await #expect(throws: StoreError.locked) {
            try await store.encryptedBackup(handle: owner.handle, id: self.id, words: self.words)
        }
    }

    @Test func rejectsBadInputAndCollisionsWithoutChangingExistingVaults() async throws {
        defer { source.cleanup(); target.cleanup() }
        let encrypted = try await makeBackup()
        let store = target.launch()
        let local = try PropertyListEncoder().encode(LibraryCatalog(folders: ["Local": []]))
        _ = try await store.create(pattern: pattern, words: otherWords, catalog: local)
        let before = try target.files()
        for invalid in ["short", otherWords] {
            await #expect(throws: BackupError.wrongWords) {
                try await store.restore(encrypted, words: invalid, newPattern: self.replacement)
            }
        }
        let damaged = try await BackupFile.read(encrypted.url)
        var bytes = try Data(contentsOf: damaged.url)
        bytes[bytes.count - 1] ^= 1
        try bytes.write(to: damaged.url)
        await #expect(throws: BackupError.damaged) {
            try await store.restore(damaged, words: self.words, newPattern: self.replacement)
        }
        await #expect(throws: StoreError.duplicatePattern) {
            try await store.restore(encrypted, words: self.words, newPattern: self.pattern)
        }
        #expect(try target.files() == before)
        let original = try source.files()
        await #expect(throws: StoreError.duplicateWords) {
            try await source.launch().restore(encrypted, words: self.words, newPattern: self.replacement)
        }
        #expect(try source.files() == original)
        #expect(try await target.launch().unlock(pattern: pattern).catalog == local)
    }

    @Test func interruptedAndLockedRestoresLeaveOnlyDiscardableStaging() async throws {
        defer { source.cleanup(); target.cleanup() }
        let encrypted = try await makeBackup()
        for failure in [StoreError.unavailable, .locked] {
            let store = target.launch()
            await #expect(throws: failure) {
                try await store.restore(encrypted, words: self.words, newPattern: self.replacement) {
                    if failure == .locked { store.lock() } else { throw failure }
                }
            }
            let staged = try target.files()
            #expect(staged.keys.contains { $0.hasSuffix(".restoring") })
            #expect(staged.keys.contains { $0.hasSuffix(".stage") })
            #expect(staged.keys.filter { $0.hasSuffix(".pending") }.count == catalog.samples.count)
            #expect(try await !target.launch().hasVaults())
            #expect(try FileManager.default.contentsOfDirectory(atPath: target.root.path).isEmpty)
        }
        let retry = try await target.launch().restore(encrypted, words: words, newPattern: replacement)
        #expect(Set(retry.lengths.keys) == Set(catalog.samples))
    }

    @Test func interruptedCleanupAfterPublicationKeepsAllRestoredFiles() async throws {
        defer { source.cleanup(); target.cleanup() }
        let encrypted = try await makeBackup()
        _ = try await target.launch().restore(encrypted, words: words, newPattern: replacement)
        let published = try target.files()

        // Recreate the state just after rename, before either kind of marker was removed.
        let slot = try #require(published.keys.first { UUID(uuidString: $0) != nil })
        try Data().write(to: target.root.appending(path: slot + ".restoring"))
        for name in published.keys where name.hasPrefix(slot + ".objects/") {
            try Data().write(to: target.root.appending(path: name + ".pending"))
        }
        let relaunched = target.launch()
        #expect(try await relaunched.hasVaults())
        let opened = try await relaunched.unlock(pattern: replacement)
        #expect(Set(opened.lengths.keys) == Set(catalog.samples))
        #expect(try target.files() == published)
    }

    @Test func outOfSpaceBeforeRestoreCommitAndRetryPreserveAnExistingVault() async throws {
        defer { source.cleanup(); target.cleanup() }
        let encrypted = try await makeBackup()
        let store = target.launch()
        let local = try PropertyListEncoder().encode(LibraryCatalog(folders: ["Keep me": []]))
        _ = try await store.create(pattern: pattern, words: otherWords, catalog: local)
        let before = try target.files()

        await #expect(throws: StoreError.unavailable) {
            try await store.restore(encrypted, words: self.words, newPattern: self.replacement) {
                throw CocoaError(.fileWriteOutOfSpace)
            }
        }
        let relaunched = target.launch()
        #expect(try await relaunched.unlock(pattern: pattern).catalog == local)
        #expect(try target.files() == before)
        await #expect(throws: StoreError.noMatch) { try await relaunched.unlock(pattern: self.replacement) }

        _ = try await relaunched.restore(encrypted, words: words, newPattern: replacement)
        let after = try target.files()
        #expect(before.allSatisfy { after[$0.key] == $0.value })
        let final = target.launch()
        #expect(try await final.unlock(pattern: pattern).catalog == local)
        #expect(try await final.unlock(pattern: replacement).lengths.count == catalog.samples.count)
    }

    @Test func oldSessionCannotReadAfterAnotherInstanceResetsAccess() async throws {
        defer { source.cleanup() }
        _ = try await makeBackup()
        let first = source.launch()
        let opened = try await first.unlock(pattern: pattern)
        _ = try await source.launch().recover(words: words, newPattern: replacement)
        await #expect(throws: StoreError.locked) {
            try await first.read(handle: opened.handle, id: 2, range: 0..<1)
        }
    }

    @Test func unknownFilesDuringCleanupNeverHideHealthySiblings() async throws {
        defer { target.cleanup() }
        let store = target.launch()
        let healthy = try PropertyListEncoder().encode(LibraryCatalog(folders: ["Kept": []]))
        _ = try await store.create(pattern: pattern, words: words, catalog: healthy)
        let interrupted = UUID().uuidString
        let directory = target.root.appending(path: interrupted + ".objects")
        let unknown = directory.appending(path: "keep")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        try Data([7]).write(to: unknown)
        try Data().write(to: target.root.appending(path: interrupted + ".restoring"))
        let fresh = target.launch()
        #expect(try await fresh.hasVaults())
        #expect(try await fresh.unlock(pattern: pattern).catalog == healthy)
        await #expect(throws: StoreError.corrupt) {
            try await fresh.create(pattern: self.replacement, words: self.otherWords, catalog: healthy)
        }
        #expect(try Data(contentsOf: unknown) == Data([7]))
    }
}
