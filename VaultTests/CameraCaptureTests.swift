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
        let capture = try CameraRecording(mode: .photo, info: [.mediaType: UTType.image.identifier, .originalImage: image])
        let source = try await capture.stage()
        #expect(source.typeIdentifier == UTType.jpeg.identifier)
        #expect(source.name.hasSuffix(".jpg"))
        let bytes = try source.read(offset: 0, count: Int(source.length))
        #expect(UIImage(data: bytes) != nil)
    }

    private func recording(_ url: URL) throws -> CameraRecording {
        try CameraRecording(mode: .video, info: [.mediaType: UTType.movie.identifier, .mediaURL: url])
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
