import Foundation

extension LibraryCatalog {
    enum FolderNameError: String, Error {
        case empty = "Enter a folder name."
        case invalid = "Choose a name without slashes or line breaks."
        case duplicate = "That folder name is already in use."
        case tooLong = "Choose a shorter folder name."
        case full = "This vault has reached its folder limit."
        case missing = "This folder is no longer available."
    }

    func folderLabel(_ key: String) -> String {
        guard folderParents?[key] != nil, let slash = key.unicodeScalars.lastIndex(of: "/") else { return key }
        return String(key.unicodeScalars[key.unicodeScalars.index(after: slash)...])
    }

    // Follow explicit links only. Older vaults may have unrelated names containing slashes.
    func folderTree(_ root: String) -> [String] {
        guard folders[root] != nil else { return [] }
        var result = [root]
        var index = 0
        while index < result.count {
            result.append(contentsOf: children(of: result[index]))
            index += 1
        }
        return result
    }

    // Build the whole rename before changing any keys, including for nested imports.
    func editingFolder(_ original: String?, name input: String) throws(FolderNameError) -> LibraryCatalog {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw .empty }
        guard !name.unicodeScalars.contains("/"), name.rangeOfCharacter(from: .controlCharacters) == nil
        else { throw .invalid }
        var next = self
        guard let original else {
            guard folders.count < Self.folderLimit else { throw .full }
            guard name.utf8.count <= Self.folderNameLimit else { throw .tooLong }
            guard !folders.keys.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame })
            else { throw .duplicate }
            next.folders[name] = []
            return next
        }
        let tree = folderTree(original)
        guard !tree.isEmpty else { throw .missing }
        next.removeFolders(tree)
        var taken = Set(next.folders.keys.map { $0.lowercased() })
        var changed: [String: String] = [:]
        var parents = next.folderParents ?? [:]
        for key in tree {
            let parent = folderParents?[key].map { changed[$0] ?? $0 }
            let label = key == original ? name : folderLabel(key)
            let path = (parent.map { $0 + "/" } ?? "") + label
            guard path.utf8.count <= Self.folderNameLimit else { throw .tooLong }
            guard taken.insert(path.lowercased()).inserted else { throw .duplicate }
            next.folders[path] = folders[key]
            changed[key] = path
            parents[path] = parent
        }
        next.folderParents = parents.isEmpty ? nil : parents
        return next
    }

    // Only the organization changes. Originals, favorites and Trash keep their IDs.
    mutating func removeFolder(_ root: String) {
        removeFolders(folderTree(root))
    }

    private mutating func removeFolders(_ keys: [String]) {
        for key in keys {
            folders[key] = nil
            folderParents?[key] = nil
        }
        if folderParents?.isEmpty == true { folderParents = nil }
    }
}
