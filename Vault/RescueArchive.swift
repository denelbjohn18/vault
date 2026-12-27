import Foundation

// A fully verified, temporary source for export review. The actor serializes
// seeks on one file handle and owns the protected transfer folder until lock.
actor RescueArchive {
    let catalog: Data
    let lengths: [Int: UInt64]

    private enum Contents {
        case inline([Int: Data])
        case streaming(BackupFile, StreamingBackup.Reader)
    }
    private let contents: Contents

    init(catalog: Data, originals: [Int: Data]) {
        self.catalog = catalog
        lengths = originals.mapValues { UInt64($0.count) }
        contents = .inline(originals)
    }

    init(file: BackupFile, words: String, check: @Sendable () throws -> Void) throws {
        try check()
        if file.isLegacy {
            let old = try BackupArchive.open(file.legacyBytes(), id: file.id, words: words)
            catalog = old.catalog
            lengths = old.originals.mapValues { UInt64($0.count) }
            contents = .inline(old.originals)
        } else {
            let reader = try file.reader(words: words, check: check)
            try reader.verify(check: check)
            catalog = reader.catalog
            lengths = reader.lengths
            contents = .streaming(file, reader)
        }
        try check()
    }

    // Make a distinct, portable backup directly from verified chunks. Omit
    // unrelated names and folder paths. Always keep both parts of a Live Photo.
    func copy(_ selection: Set<Int>, words: String, check: @Sendable () throws -> Void) throws -> BackupFile {
        try check()
        let source = try PropertyListDecoder().decode(LibraryCatalog.self, from: catalog)
        guard !selection.isEmpty, selection.isSubset(of: Set(source.activeItems)) else { throw BackupError.damaged }
        let resources = source.resources(for: selection)
        let subset = LibraryCatalog(samples: source.samples.filter(selection.contains),
                                    favorites: source.favorites.intersection(selection),
                                    hideFilenames: source.hideFilenames, hideCovers: source.hideCovers,
                                    media: source.media?.filter { resources.contains($0.key) })
        let sizes = lengths.filter { resources.contains($0.key) }
        try subset.validate(resourceIDs: Set(sizes.keys))
        let encoded = try PropertyListEncoder().encode(subset)
        let file = try BackupFile(id: UUID())
        try StreamingBackup.write(to: file.url, id: file.id, words: words, catalog: encoded,
                                  lengths: sizes, check: check) { try read($0, range: $1) }
        let reader = try file.reader(words: words, check: check)
        guard reader.catalog == encoded, reader.lengths == sizes else { throw BackupError.damaged }
        try reader.verify(check: check)
        try check()
        return file
    }

    func read(_ id: Int, range: Range<UInt64>) throws -> Data {
        let block = UInt64(StreamResource.chunkSize)
        guard let length = lengths[id], range.upperBound <= length,
              range.upperBound - range.lowerBound <= block else { throw BackupError.damaged }
        switch contents {
        case .inline(let originals):
            guard let bytes = originals[id] else { throw BackupError.damaged }
            return bytes.subdata(in: Int(range.lowerBound)..<Int(range.upperBound))
        case .streaming(_, let reader):
            var start = range.lowerBound
            var result = Data()
            while start < range.upperBound {
                try Task.checkCancellation()
                let offset = start - start % block
                let end = min(offset + block, range.upperBound)
                let chunk = try reader.read(id, offset: offset, count: Int(min(block, length - offset)))
                result.append(chunk[Int(start - offset)..<Int(end - offset)])
                start = end
            }
            return result
        }
    }
}
