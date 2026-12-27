import AVFoundation
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Vault

@MainActor
struct CameraCaptureTests {
    @Test func unavailableHardwareAndDeniedCameraNeverPromptForMicrophone() async {
        var requests = [AVMediaType]()
        await #expect(throws: CameraError.unavailable) {
            try await CameraMode.video.authorize(available: []) {
                requests.append($0)
                return true
            }
        }
        #expect(requests.isEmpty)
        await #expect(throws: CameraError.cameraDenied) {
            try await CameraMode.video.authorize(available: [UTType.movie.identifier]) {
                requests.append($0)
                return false
            }
        }
        #expect(requests == [.video])
    }

    @Test func microphoneIsRequestedOnlyForVideo() async throws {
        let available = [UTType.image.identifier, UTType.movie.identifier]
        var requests = [AVMediaType]()
        try await CameraMode.photo.authorize(available: available) {
            requests.append($0)
            return true
        }
        #expect(requests == [.video])
        requests.removeAll()
        await #expect(throws: CameraError.microphoneDenied) {
            try await CameraMode.video.authorize(available: available) {
                requests.append($0)
                return $0 == .video
            }
        }
        #expect(requests == [.video, .audio])
    }

    @Test func intentionallySilentVideoNeverAsksForMicrophone() async throws {
        var requests = [AVMediaType]()
        try await CameraMode.silentVideo.authorize(available: [UTType.movie.identifier]) {
            requests.append($0)
            return $0 == .video
        }
        #expect(requests == [.video])
    }

    @Test func cancellationDuringCameraPromptSkipsMicrophone() async {
        var requests = [AVMediaType]()
        let task = Task {
            try await CameraMode.video.authorize(available: [UTType.movie.identifier]) {
                requests.append($0)
                withUnsafeCurrentTask { $0?.cancel() }
                return true
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(requests == [.video])
    }

    @Test func stillStagesAsReadableJPEGFromMemory() async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 6, height: 6)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 6, height: 6))
        }
        let capture = try CameraRecording(photo: [.mediaType: UTType.image.identifier, .originalImage: image])
        let source = try await capture.stage()
        #expect(source.typeIdentifier == UTType.jpeg.identifier)
        #expect(source.name.hasSuffix(".jpg"))
        let bytes = try source.read(offset: 0, count: Int(source.length))
        #expect(UIImage(data: bytes) != nil)
    }

    @Test(.timeLimit(.minutes(1))) func recordingDelegateProtectsMovieAndRemovesInterruptedFile() async throws {
        enum Event { case started, rejected, unexpected }
        let (events, stream) = AsyncStream<Event>.makeStream()
        defer { stream.finish() }
        var iterator = events.makeAsyncIterator()
        let delegate = try MovieDelegate { stream.yield(.started) } finished: { result in
            if case .failure = result { stream.yield(.rejected) }
            else { stream.yield(.unexpected) }
        }
        let output = AVCaptureMovieFileOutput()
        try Data([1, 2]).write(to: delegate.url)
        delegate.fileOutput(output, didStartRecordingTo: delegate.url, from: [])
        try #require(await iterator.next() == .started)
        #if !targetEnvironment(simulator)
        let attributes = try FileManager.default.attributesOfItem(atPath: delegate.url.path)
        #expect(attributes[.protectionKey] as? FileProtectionType == .complete)
        #endif
        delegate.fileOutput(output, didFinishRecordingTo: delegate.url, from: [], error: CameraError.failed)
        #expect(await iterator.next() == .rejected)
        #expect(!FileManager.default.fileExists(atPath: delegate.url.path))
    }

    @Test(.timeLimit(.minutes(1))) func automaticStopRequiresSuccessfulCompletionAndExpectedPath() async throws {
        for (success, samePath) in [(true, true), (true, false), (false, true)] {
            let (events, stream) = AsyncStream<Bool>.makeStream()
            defer { stream.finish() }
            var it = events.makeAsyncIterator()
            let delegate = try MovieDelegate {} finished: { result in
                if case .success(let movie?) = result {
                    stream.yield(movie.endedEarly)
                    movie.discard()
                } else { stream.yield(false) }
            }
            try Data([7, 8]).write(to: delegate.url)
            let url = samePath ? delegate.url : delegate.url.appendingPathExtension("other")
            let error = NSError(domain: AVFoundationErrorDomain, code: AVError.Code.maximumFileSizeReached.rawValue,
                                userInfo: [AVErrorRecordingSuccessfullyFinishedKey: success])
            delegate.fileOutput(AVCaptureMovieFileOutput(), didFinishRecordingTo: url, from: [], error: error)
            #expect(await it.next() == (success && samePath))
            #expect(FileManager.default.fileExists(atPath: delegate.url.path) == !samePath)
        }
    }

    @Test func recordingLimitsLeaveRoomForEncryptedCopy() throws {
        for available: UInt64? in [nil, 0, 70 << 20] {
            #expect(throws: InsufficientImportSpace.self) { try RecordingBudget(available: available) }
        }
        for bytes: UInt64 in [96 << 20, 10 << 30, 1 << 40] {
            let budget = try RecordingBudget(available: bytes)
            let limit = UInt64(budget.maximumBytes)
            let reserve = UInt64(budget.minimumFreeBytes)
            #expect(limit <= StreamResource.maxLength)
            #expect(limit + reserve <= bytes)
            #expect(try ImportSpace.fileBytes(limit) + (64 << 20) <= reserve)
        }
    }

    @Test func movieCanRetryAfterLowSpaceBeforeStaging() async throws {
        let installation = BackupRestoreTests.Installation()
        defer { installation.cleanup() }
        let store = installation.launch()
        let opened = try await store.create(pattern: [0,1,2,3,4,9,14,19],
            words: "one two three four five six seven eight nine", catalog: PropertyListEncoder().encode(LibraryCatalog()))
        let library = try SampleLibrary(store: store, opened: opened)
        for lock in [false, true] {
            let folder = try TransferFolder()
            let url = folder.url.appending(path: "Test.mov")
            let bytes = Data(repeating: 42, count: 256 << 10)
            try bytes.write(to: url)
            let capture = try recording(url)
            let reservation = try library.reserveImport()
            await #expect(throws: InsufficientImportSpace.self) {
                try await capture.stage(reservation: reservation, space: ImportSpace { _ in 128 << 10 })
            }
            #expect(!FileManager.default.fileExists(atPath: url.path))
            if lock {
                store.lock()
                await #expect(throws: StoreError.locked) { try await capture.stage(reservation: reservation) }
                if case .movie(let file, _, _) = capture {
                    #expect(throws: (any Error).self) { try file.seek(toOffset: 0) }
                }
            } else {
                let source = try await capture.stage(reservation: library.reserveImport())
                #expect(try source.read(offset: 0, count: bytes.count) == bytes)
            }
        }
    }

    private func recording(_ url: URL) throws -> CameraRecording {
        try CameraRecording(movie: url)
    }

    @Test func moviePathIsGoneBeforeEncryptionAndBytesSurviveStaging() async throws {
        let folder = try TransferFolder()
        let url = folder.url.appending(path: "Camera.MOV")
        let bytes = Data(repeating: 5, count: StreamResource.chunkSize) + Data([6, 7])
        try bytes.write(to: url)
        let capture = try recording(url)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        let source = try await capture.stage()
        #expect(source.typeIdentifier == UTType.quickTimeMovie.identifier)
        #expect(source.length == UInt64(bytes.count))
        #expect(try source.read(offset: UInt64(bytes.count - 3), count: 3) == Data([5, 6, 7]))
    }

    @Test func cancelledMovieLeavesNoTemporaryPath() async throws {
        let folder = try TransferFolder()
        let url = folder.url.appending(path: "Camera.mov")
        try Data([1]).write(to: url)
        let capture = try recording(url)
        let task = Task { try await capture.stage() }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func rejectsEmptyMovieAndNeverFollowsLinks() throws {
        let folder = try TransferFolder()
        let url = folder.url.appending(path: "Camera.mov")
        let link = folder.url.appending(path: "Link.mov")
        try Data().write(to: url)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
        #expect(throws: CameraError.failed) { try recording(link) }
        #expect(FileManager.default.fileExists(atPath: url.path))
        #expect(throws: CameraError.failed) { try recording(url) }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}
