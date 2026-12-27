import Foundation
import os
import Testing
@testable import Vault

struct FolderImportTests {
    private let manager = FileManager.default

    private func directory(_ url: URL) throws -> URL {
        try manager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func folderChangesPreserveFilesTrashAndUnrelatedSlashNames() throws {
        var catalog = LibraryCatalog(samples: [1, 2, 3, 4], favorites: [1, 4],
                                     folders: ["Trip": [1], "Trip/Day": [2], "Trip/Day/Empty": [], "Trip/Old": [3]],
                                     folderParents: ["Trip/Day": "Trip", "Trip/Day/Empty": "Trip/Day"], trash: [2])
        let original = catalog
        catalog = try catalog.editingFolder("Trip", name: "  Holiday  ")
        #expect(catalog.folders["Trip/Old"] == [3])
        #expect(catalog.folders["Holiday/Day"] == [2])
        #expect(catalog.folderParents?["Holiday/Day/Empty"] == "Holiday/Day")
        catalog = try catalog.editingFolder("Holiday/Day", name: "Evening")
        #expect(catalog.children(of: "Holiday") == ["Holiday/Evening"])
        #expect(catalog.folders["Holiday/Evening/Empty"] == [])
        try catalog.validate(resourceIDs: [1, 2, 3, 4])
        catalog.removeFolder("Holiday")
        try catalog.validate(resourceIDs: [1, 2, 3, 4])
        #expect(catalog.folders == ["Trip/Old": [3]])
        #expect(catalog.folderParents == nil)
        #expect(catalog.samples == original.samples)
        #expect(catalog.trash == original.trash)
        #expect(catalog.favorites == original.favorites)
    }

    @Test func rejectsInvalidFolderEditsBeforeChangingAnyKeys() throws {
        let catalog = LibraryCatalog(folders: ["Trip": [], "Trip/Day": [], "New/Day": []],
                                     folderParents: ["Trip/Day": "Trip"])
        for name in [" ", "TRIP", "bad/name", "two\nlines"] {
            #expect(throws: LibraryCatalog.FolderNameError.self) { try catalog.editingFolder(nil, name: name) }
        }
        #expect(throws: LibraryCatalog.FolderNameError.duplicate) { try catalog.editingFolder("Trip", name: "new") }
        #expect(throws: LibraryCatalog.FolderNameError.tooLong) {
            try catalog.editingFolder("Trip", name: String(repeating: "a", count: LibraryCatalog.folderNameLimit))
        }
        let renamed = try catalog.editingFolder("Trip", name: "TRIP")
        #expect(renamed.children(of: "TRIP") == ["TRIP/Day"])
        #expect(catalog.children(of: "Trip") == ["Trip/Day"])
    }

    @Test func preservesParentsHiddenFilesAndEmptyFolders() async throws {
        let temp = try TransferFolder()
        let root = try directory(temp.url.appending(path: "Trip"))
        let day = try directory(root.appending(path: "Day 1"))
        _ = try directory(day.appending(path: "Empty"))
        let other = try directory(root.appending(path: "Day 2"))
        try Data([1]).write(to: day.appending(path: "same.txt"))
        try Data([2]).write(to: other.appending(path: "same.txt"))
        try Data([3]).write(to: root.appending(path: ".notes"))
        try Data().write(to: day.appending(path: ".DS_Store"))

        let progress = OSAllocatedUnfairLock(initialState: [Int]())
        let tree = try await FolderImport.prepare(root, limit: 3) { count, total in
            if total == 3 { progress.withLock { $0.append(count) } }
        }
        #expect(progress.withLock { $0 } == [0, 3])
        #expect(tree.paths == ["Trip", "Trip/Day 1", "Trip/Day 1/Empty", "Trip/Day 2"])
        #expect(tree.parents == ["Trip", "Trip/Day 1", "Trip/Day 2"])
        #expect(tree.files.map(\.name) == [".notes", "same.txt", "same.txt"])
        #expect(try Data(contentsOf: day.appending(path: "same.txt")) == Data([1]))
        try manager.removeItem(at: root)
        #expect(try tree.files.map { try $0.read(offset: 0, count: 1) } == [Data([3]), Data([1]), Data([2])])
        withExtendedLifetime(temp) {}
    }

    @Test func countsAllFoldersAndFilesIncludingTheRoot() async throws {
        let temp = try TransferFolder()
        let root = try directory(temp.url.appending(path: "Trip"))
        for index in 1..<LibraryCatalog.folderLimit {
            _ = try directory(root.appending(path: String(index)))
        }
        let empty = try await FolderImport.prepare(root, limit: 0)
        #expect(empty.paths.count == LibraryCatalog.folderLimit)
        #expect(empty.files.isEmpty && empty.parents.isEmpty)
        try Data().write(to: root.appending(path: "1/zero"))
        await #expect(throws: StoreError.tooLarge) { try await FolderImport.prepare(root, limit: 0) }
        _ = try directory(root.appending(path: "excess"))
        await #expect(throws: StoreError.tooLarge) { try await FolderImport.prepare(root, limit: 1) }
        withExtendedLifetime(temp) {}
    }

    @Test func rejectsLinksAtRootAndInsideTheSelection() async throws {
        let temp = try TransferFolder()
        let root = try directory(temp.url.appending(path: "Trip"))
        let file = root.appending(path: "good.txt")
        try Data([1]).write(to: file)
        let link = root.appending(path: ".hidden")
        try manager.createSymbolicLink(at: link, withDestinationURL: temp.url)
        for url in [root, link, file] {
            await #expect(throws: StoreError.unavailable) { try await FolderImport.prepare(url, limit: 5) }
        }
        try manager.removeItem(at: link)
        try manager.createSymbolicLink(at: link, withDestinationURL: file)
        await #expect(throws: StoreError.unavailable) { try await FolderImport.prepare(root, limit: 5) }
        withExtendedLifetime(temp) {}
    }

    @Test func failsTheEntireSelectionForPlaceholdersAndPackages() async throws {
        let temp = try TransferFolder()
        let root = try directory(temp.url.appending(path: "Trip"))
        try Data([1]).write(to: root.appending(path: "good.txt"))
        let placeholder = root.appending(path: ".photo.jpg.icloud")
        try Data().write(to: placeholder)
        await #expect(throws: StoreError.unavailable) { try await FolderImport.prepare(root, limit: 5) }
        try manager.removeItem(at: placeholder)
        _ = try directory(root.appending(path: "Other.app"))
        await #expect(throws: StoreError.unavailable) { try await FolderImport.prepare(root, limit: 5) }
        withExtendedLifetime(temp) {}
    }

    @Test func cancellationStopsBeforeReading() async throws {
        let temp = try TransferFolder()
        let pending = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await FolderImport.prepare(temp.url, limit: 1)
        }
        await #expect(throws: CancellationError.self) { try await pending.value }
    }
}
