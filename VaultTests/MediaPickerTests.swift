import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Vault

@MainActor
struct MediaPickerTests {
    @Test func stagesProviderFilesInSelectionOrderAndRetainsVerifiedBytes() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let names = ["Second.mov", "First.png"]
        let payloads = [Data([2, 4, 6]), Data([1, 3])]
        let types: [UTType] = [.quickTimeMovie, .png]
        let providers = try names.indices.map { index in
            let url = directory.appending(path: names[index])
            try payloads[index].write(to: url)
            let provider = NSItemProvider()
            provider.suggestedName = names[index]
            provider.registerFileRepresentation(forTypeIdentifier: types[index].identifier,
                                                fileOptions: [], visibility: .all) { complete in
                complete(url, false, nil)
                return nil
            }
            return provider
        }
        let sources = try await MediaSelection.photos(providers).prepare(limit: 2)
        #expect(sources.map(\.name) == names)
        #expect(sources.map(\.typeIdentifier) == types.map(\.identifier))
        #expect(sources.map(\.length) == [3, 2])
        for (index, source) in sources.enumerated() {
            let original = directory.appending(path: names[index])
            #expect(try Data(contentsOf: original) == payloads[index])
            try FileManager.default.removeItem(at: original)
            #expect(try source.read(offset: 0, count: payloads[index].count) == payloads[index])
        }
    }

    @Test func importReviewHidesBothNamesButKeepsOriginalMetadata() throws {
        let staging = try MediaStaging()
        let photo = try staging.copy(.legacy(Data([1])), metadata: .init(name: "Coast.jpg", typeIdentifier: "public.jpeg"))
        let movie = try staging.copy(.legacy(Data([2])), metadata: .init(name: "Waves.mov", typeIdentifier: "com.apple.quicktime-movie"))
        let pair = try photo.paired(with: movie)
        let hidden = pair.reviewLabels(index: 2, hideFilenames: true)
        #expect(hidden.title == "Private item 3")
        #expect(hidden.motion == "Live Photo")
        let visible = pair.reviewLabels(index: 2, hideFilenames: false)
        #expect(visible.title == "Coast.jpg")
        #expect(visible.motion == "Live Photo · Waves.mov")
        #expect(movie.reviewLabels(index: 0, hideFilenames: true).title == "Private item 1")
        #expect(movie.reviewLabels(index: 0, hideFilenames: true).motion == nil)
    }

    @Test func livePhotoRequiresOneFreeItemBeforeLoading() async {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.livePhoto.identifier, visibility: .all) { done in
            Issue.record("Should reject a full batch before loading a resource")
            done(nil, StoreError.unavailable)
            return nil
        }
        await #expect(throws: StoreError.tooLarge) { try await MediaSelection.photos([provider]).prepare(limit: 0) }
    }

    @Test func playbackAllowsLocalMediaAndRejectsPlaylistsAndDocuments() {
        for type: UTType in [.quickTimeMovie, .mpeg4Movie, .mp3, .wav, .mpeg4Audio] {
            let media = MediaMetadata(name: "Test", typeIdentifier: type.identifier)
            #expect(media.playbackType == type)
        }
        for identifier in ["public.m3u-playlist", "com.apple.m3u8-playlist", "public.url", "com.adobe.pdf", "public.data"] {
            #expect(MediaMetadata(name: "File", typeIdentifier: identifier).playbackType == nil)
        }
    }

    @Test func movieWinsOverStillPreviewAndUsesDeliveredExtension() async throws {
        let folder = try TransferFolder()
        let movie = folder.url.appending(path: "Original.mov")
        let photo = folder.url.appending(path: "Poster.jpg")
        try Data([1]).write(to: photo)
        try Data([2]).write(to: movie)
        let provider = NSItemProvider()
        provider.suggestedName = "Original.heic"
        for (type, url) in [(UTType.jpeg, photo), (.quickTimeMovie, movie)] {
            provider.registerFileRepresentation(forTypeIdentifier: type.identifier, fileOptions: [], visibility: .all) { completion in
                completion(url, false, nil)
                return nil
            }
        }
        let files = try await MediaSelection.photos([provider]).prepare(limit: 1)
        let chosen = try #require(files.first)
        #expect(chosen.metadata.isVideo && chosen.name == "Original.mov")
        #expect(try chosen.read(offset: 0, count: 1) == Data([2]))
    }

    @Test func filenameValidationPreservesUnicodeAndByteLimits() {
        let boundary = String(repeating: "é", count: 127) + "a"
        for name in ["café.jpg", "e\u{301}.png", "📷.heic", boundary] {
            #expect(MediaMetadata(name: name, typeIdentifier: "public.data").valid)
        }
        for name in ["", ".", "..", "x/\u{301}y", "x\\y", "x:y", "x\0y", "x\ny", "x\u{7f}y", boundary + "a"] {
            #expect(!MediaMetadata(name: name, typeIdentifier: "public.data").valid)
        }
    }

    @Test func stagingRejectsFoldersLinksAndInvalidNames() async throws {
        let folder = try TransferFolder()
        let input = folder.url.appending(path: "input.png")
        try Data([1]).write(to: input)
        let link = folder.url.appending(path: "link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: input)
        let staging = try MediaStaging()
        for url in [folder.url, link] {
            #expect(throws: StoreError.unavailable) { try staging.copy(url, name: nil, typeIdentifier: nil) }
        }
        for name in ["../escape", "/folder/data", "bad:name", ".."] {
            #expect(!MediaMetadata(name: name, typeIdentifier: "public.data").valid)
        }
        #expect(throws: CancellationError.self) {
            try staging.copy(input, name: nil, typeIdentifier: nil) { throw CancellationError() }
        }
    }

    @Test func refusesOversizedSelectionsBeforeOpeningFiles() async {
        let files = MediaSelection.files([URL.temporaryDirectory, URL.temporaryDirectory])
        await #expect(throws: StoreError.tooLarge) { try await files.prepare(limit: 1) }
    }

    @Test(.timeLimit(.minutes(1))) func cancellationDoesNotWaitForProviderCallback() async {
        let (started, start) = AsyncStream<Void>.makeStream()
        let (delayed, release) = AsyncStream<Void>.makeStream()
        let provider = NSItemProvider()
        provider.registerFileRepresentation(forTypeIdentifier: UTType.png.identifier,
                                            fileOptions: [], visibility: .all) { complete in
            start.finish()
            Task {
                for await _ in delayed {}
                complete(nil, false, CancellationError())
            }
            return nil
        }
        let pending = Task { try await MediaSelection.photos([provider]).prepare(limit: 1) }
        for await _ in started {}
        pending.cancel()
        await #expect(throws: CancellationError.self) { try await pending.value }
        release.finish()
    }
}
