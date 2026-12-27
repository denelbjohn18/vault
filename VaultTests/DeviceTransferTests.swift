#if VAULT_DEVICE_TRANSFER
import AVFoundation
import Photos
import Testing
import UniformTypeIdentifiers
@testable import Vault

// Opt-in hosted tests. Only these named test artifacts cross the app sandbox.
private enum TransferCheck {
    static let words = "one two three four five six seven eight nine"
    static let local = [0, 1, 2, 3, 4, 9, 14, 19]
    static let replacement = [20, 21, 22, 23, 24, 19, 14, 9]
    static let original = URL.cachesDirectory.appending(path: "VaultTestOutbound.vaultbackup")
    static let reply = URL.cachesDirectory.appending(path: "VaultTestReturn.vaultbackup")
    static let sound = URL.cachesDirectory.appending(path: "VaultTestSound.m4a")

    @MainActor static func save(_ library: SampleLibrary, to destination: URL) async throws {
        let archive = try await library.makeBackup(words: words)
        // Fail instead of replacing a previous rehearsal.
        try FileManager.default.copyItem(at: archive.url, to: destination)
        withExtendedLifetime(archive) {}
    }

    @available(iOS 26, *)
    @MainActor static func receive(_ url: URL, compareWith source: URL, sendBack: Bool) async throws {
        let installation = BackupRestoreTests.Installation()
        defer { installation.cleanup() }
        let destination = installation.launch()
        let old = LibraryCatalog(folders: ["Unrelated": []])
        _ = try await destination.create(pattern: local, words: "ten two three four five six seven eight nine",
                                         catalog: PropertyListEncoder().encode(old))
        let backup = try await BackupFile.read(url)
        let before = try installation.files()
        await #expect(throws: BackupError.wrongWords) {
            try await destination.restore(backup, words: "zero two three four five six seven eight nine", newPattern: replacement)
        }
        #expect(try installation.files() == before)
        try await backup.verify(words: words)
        _ = try await destination.restore(backup, words: words, newPattern: replacement)
        destination.lock()
        let reopened = installation.launch()
        let unrelated = try await reopened.unlock(pattern: local)
        #expect(try PropertyListDecoder().decode(LibraryCatalog.self, from: unrelated.catalog) == old)
        let library = try SampleLibrary(store: reopened, opened: await reopened.unlock(pattern: replacement))
        let reference = try await BackupFile.read(source)
        let reader = try reference.reader(words: words, check: Task.checkCancellation)
        defer { withExtendedLifetime(reference) {} }
        #expect(try PropertyListDecoder().decode(LibraryCatalog.self, from: reader.catalog) == library.catalog)
        #expect(library.lengths == reader.lengths)
        #expect(library.catalog.children(of: "Trip/Day") == ["Trip/Day/Empty"])
        #expect(library.folders["Trip/Day/Empty"] == [])
        #expect(library.favorites == [14])
        for (id, length) in reader.lengths {
            var offset: UInt64 = 0
            repeat {
                let end = min(length, offset + UInt64(StreamResource.chunkSize))
                let bytes = try await library.read(id, range: offset..<end)
                let expected = try reader.read(id, offset: offset, count: Int(end - offset))
                try #require(bytes == expected)
                offset = end
            } while offset < length
        }
        let motion = try #require(library.media[14]?.motionID)
        let player = MoviePlayback(library: library, id: motion, length: try #require(library.lengths[motion]),
                                   type: .quickTimeMovie)
        defer { player.stop() }
        try #require(try await player.hasAudio())
        let review = ExportSession()
        review.review([14], originals: [:], media: library.media) { library.isUnlocked }
        let export = try await OriginalExport.prepare(review.files, library: library)
        defer { export.discard() }
        try #require(export.urls.count == 2)
        _ = try await LivePhotoIntegrationTests().load(export.urls)
        try await requireAudibleSamples(export.urls[1])
        if sendBack { try await save(library, to: reply) }
        reopened.lock()
        await #expect(throws: StoreError.locked) { try await library.read(motion, range: 0..<1) }
    }

    @available(iOS 26, *)
    static func requireAudibleSamples(_ url: URL) async throws {
        let asset = AVURLAsset(url: url, options: [AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue])
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        let track = try #require(tracks.first)
        let reader = try AVAssetReader(asset: asset)
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
                                       AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
        let output = reader.outputProvider(for: AVAssetReaderTrackOutput(track: track, outputSettings: settings))
        try reader.start()
        var nonSilent = false
        while let sample = try await output.next() {
            let loud = try sample.withUnsafeSampleBuffer { buffer -> Bool in
                let data = try #require(buffer.dataBuffer)
                let length = CMBlockBufferGetDataLength(data)
                guard length >= 2, length.isMultiple(of: 2) else { return false }
                var values = [Int16](repeating: 0, count: length / 2)
                let status = values.withUnsafeMutableBytes { bytes in
                    CMBlockBufferCopyDataBytes(data, atOffset: 0, dataLength: bytes.count, destination: bytes.baseAddress!)
                }
                try #require(status == noErr)
                return values.contains { $0.magnitude > 256 }
            }
            nonSilent = nonSilent || loud
        }
        try #require(nonSilent)
    }
}

struct CapturePlaybackTests {
    @Test @MainActor func reviewEncryptedRecordingWithAndWithoutSound() async throws {
        guard #available(iOS 26, *) else { throw StoreError.unavailable }
        for sound in [false, true] {
            let folder = try TransferFolder()
            defer { withExtendedLifetime(folder) {} }
            let url = folder.url.appending(path: "Capture.mov")
            try await LivePhotoIntegrationTests().makePair(jpeg: folder.url.appending(path: "Still.jpg"),
                                                          mov: url, sound: sound ? TransferCheck.sound : nil)
            let original = try Data(contentsOf: url)
            let capture = try CameraRecording(movie: url)
            try #require(!FileManager.default.fileExists(atPath: url.path))
            let staged = try await capture.stage()
            #expect(try await staged.readPreview(0..<staged.length) == original)
            var unlocked = true
            let player = try MoviePlayback(capture: staged) { unlocked }
            defer { player.stop() }
            try await player.checkRecording(sound: sound)
            await #expect(throws: CameraError.failed) { try await player.checkRecording(sound: !sound) }
            unlocked = false
            await #expect(throws: StoreError.locked) { try await player.hasAudio() }
            player.stop()
            #expect(player.player.currentItem == nil)
        }
    }
}

struct TransferSenderTests {
    @Test @MainActor func prepareOutbound() async throws {
        guard #available(iOS 26, *) else { throw StoreError.unavailable }
        let installation = BackupRestoreTests.Installation()
        let scratch = try TransferFolder()
        defer { installation.cleanup(); withExtendedLifetime(scratch) {} }
        let store = installation.launch()
        let opened = try await store.create(pattern: TransferCheck.local, words: TransferCheck.words,
                                            catalog: PropertyListEncoder().encode(LibraryCatalog()))
        let library = try SampleLibrary(store: store, opened: opened)
        let trip = scratch.url.appending(path: "Trip")
        let day = trip.appending(path: "Day")
        try FileManager.default.createDirectory(at: day.appending(path: "Empty"), withIntermediateDirectories: true)
        try Data(repeating: 0x52, count: 8 * StreamResource.chunkSize + 37).write(to: day.appending(path: "Report.bin"))
        try await library.importFolder(FolderImport.prepare(trip, limit: 1, reservation: library.reserveImport()), to: nil)
        let fixture = LivePhotoIntegrationTests()
        let jpeg = scratch.url.appending(path: "Bars.jpg")
        let mov = scratch.url.appending(path: "Bars.mov")
        try await fixture.makePair(jpeg: jpeg, mov: mov, sound: TransferCheck.sound)
        try await TransferCheck.requireAudibleSamples(mov)
        let photo = try await fixture.load([jpeg, mov])
        let pair = try await MediaSelection.photos([LivePhotoTestProvider(photo)]).prepare(limit: 2, reservation: library.reserveImport())
        let still = try #require(pair.first)
        let video = try #require(still.motion)
        for (source, file) in [(still, jpeg), (video, mov)] {
            let input = try Data(contentsOf: file)
            try #require(source.length == UInt64(input.count))
            try #require(try source.read(offset: 0, count: input.count) == input)
        }
        try await library.importMedia(pair, to: "Trip/Day")
        try #require(await library.change { $0.favorites = [14] })
        try await TransferCheck.save(library, to: TransferCheck.original)
    }
}

struct TransferReceiverTests {
    @Test @MainActor func restoreAndSendBack() async throws {
        guard #available(iOS 26, *) else { throw StoreError.unavailable }
        try await TransferCheck.receive(TransferCheck.original, compareWith: TransferCheck.original, sendBack: true)
    }
}

struct TransferReturnTests {
    @Test @MainActor func restoreAndCompareWithOriginal() async throws {
        guard #available(iOS 26, *) else { throw StoreError.unavailable }
        try await TransferCheck.receive(TransferCheck.reply, compareWith: TransferCheck.original, sendBack: false)
    }
}

struct TransferCleanupTests {
    @Test func discardRehearsalArchives() throws {
        for url in [TransferCheck.original, TransferCheck.reply, TransferCheck.sound] where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}
#endif
