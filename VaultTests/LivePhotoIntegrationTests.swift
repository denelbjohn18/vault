#if (VAULT_LIVE_REHEARSAL && targetEnvironment(simulator)) || VAULT_DEVICE_TRANSFER
import AVFoundation
import ImageIO
import Photos
import Testing
import UniformTypeIdentifiers
@testable import Vault

struct LivePhotoIntegrationTests {
    @MainActor @Test(.timeLimit(.minutes(1)))
    func importsMatchedPair() async throws {
        guard #available(iOS 26, *) else { return }
        let folder = try TransferFolder()
        defer { withExtendedLifetime(folder) {} }
        let jpeg = folder.url.appending(path: "Bars.jpg")
        let mov = folder.url.appending(path: "Bars.mov")
        try await makePair(jpeg: jpeg, mov: mov)
        let photo = try await load([jpeg, mov])
        let provider = LivePhotoTestProvider(photo)
        let sources = try await MediaSelection.photos([provider]).prepare(limit: 1)
        let still = try #require(sources.first)
        let motion = try #require(still.motion)
        let player = try MoviePlayback(capture: motion, authorized: { true })
        defer { player.stop() }
        try await player.checkRecording(sound: false)
        var recoveredFiles = [URL]()
        for (source, file) in [(still, jpeg), (motion, mov)] {
            let expected = try Data(contentsOf: file)
            #expect(source.length == UInt64(expected.count))
            let recovered = try source.read(offset: 0, count: expected.count)
            #expect(recovered == expected)
            let copy = folder.url.appending(path: "Recovered." + file.pathExtension)
            try recovered.write(to: copy, options: .withoutOverwriting)
            recoveredFiles.append(copy)
        }
        let restored = try await load(recoveredFiles)
        #expect(restored.size == CGSize(width: 320, height: 240))
        let frames = AVAssetImageGenerator(asset: AVURLAsset(url: recoveredFiles[1]))
        frames.requestedTimeToleranceBefore = .zero
        frames.requestedTimeToleranceAfter = .zero
        let first = try await frames.image(at: .zero).image
        let last = try await frames.image(at: CMTime(value: 27, timescale: 30)).image
        let firstBytes = try #require(first.dataProvider?.data)
        let lastBytes = try #require(last.dataProvider?.data)
        #expect(!CFEqual(firstBytes, lastBytes))
    }

    func load(_ files: [URL]) async throws -> PHLivePhoto {
        try await withCheckedThrowingContinuation { reply in
            PHLivePhoto.request(withResourceFileURLs: files, placeholderImage: nil,
                                targetSize: .zero, contentMode: .aspectFit) { photo, info in
                guard info[PHLivePhotoInfoIsDegradedKey] as? Bool != true else { return }
                if let photo { reply.resume(returning: photo) }
                else { reply.resume(throwing: info[PHLivePhotoInfoErrorKey] as? Error ?? StoreError.unavailable) }
            }
        }
    }

    @MainActor @Test(.timeLimit(.minutes(1)))
    func playableAutomaticStopReachesEncryptedReview() async throws {
        guard #available(iOS 26, *) else { return }
        let folder = try TransferFolder()
        defer { withExtendedLifetime(folder) {} }
        let (events, stream) = AsyncStream<CameraRecording?>.makeStream()
        defer { stream.finish() }
        var it = events.makeAsyncIterator()
        let delegate = try MovieDelegate {} finished: { result in stream.yield(try? result.get()) }
        try await makePair(jpeg: folder.url.appending(path: "Frame.jpg"), mov: delegate.url)
        let error = NSError(domain: AVFoundationErrorDomain, code: AVError.Code.maximumFileSizeReached.rawValue,
                            userInfo: [AVErrorRecordingSuccessfullyFinishedKey: true])
        delegate.fileOutput(AVCaptureMovieFileOutput(), didFinishRecordingTo: delegate.url, from: [], error: error)
        let result = await it.next() ?? nil
        let movie = try #require(result)
        #expect(movie.endedEarly)
        let clip = try await movie.stage()
        let player = try MoviePlayback(capture: clip, authorized: { true })
        defer { player.stop() }
        try await player.checkRecording(sound: false)
        await #expect(throws: CameraError.failed) { try await player.checkRecording(sound: true) }
    }

    // Make one second of moving test bars. The JPEG is the middle frame.
    @available(iOS 26, *)
    func makePair(jpeg: URL, mov: URL, sound: URL? = nil) async throws {
        let id = UUID().uuidString
        let writer = try AVAssetWriter(outputURL: mov, fileType: .mov)
        let identifier = AVMutableMetadataItem()
        identifier.identifier = .quickTimeMetadataContentIdentifier
        identifier.value = id as NSString
        identifier.dataType = kCMMetadataBaseDataType_UTF8 as String
        writer.metadata = [identifier]
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 240
        ])
        let attributes = CVPixelBufferCreationAttributes(pixelFormatType: .init(rawValue: kCVPixelFormatType_32BGRA),
                                                          size: .init(width: 320, height: 240))
        let frames = writer.inputPixelBufferReceiver(for: video, pixelBufferAttributes: attributes)
        let key = "mdta/com.apple.quicktime.still-image-time"
        let specs = [[kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier: key as CFString,
                      kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType: kCMMetadataBaseDataType_SInt8]]
        var format: CMFormatDescription?
        CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: nil,
            metadataType: kCMMetadataFormatType_Boxed, metadataSpecifications: specs as CFArray, formatDescriptionOut: &format)
        let hint = try #require(format)
        let input = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: hint)
        let markers = writer.inputMetadataReceiver(for: input)
        // Optional, short, locally supplied AAC fixture. No personal Photos or microphone access.
        if let sound {
            let clip = AVURLAsset(url: sound)
            let tracks = try await clip.loadTracks(withMediaType: .audio)
            let track = try #require(tracks.first)
            let formats = try await track.load(.formatDescriptions)
            let reader = try AVAssetReader(asset: clip)
            let samples = reader.outputProvider(for: AVAssetReaderTrackOutput(track: track, outputSettings: nil))
            let format = try #require(formats.first)
            let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: format)
            let sink = writer.inputReceiver(for: audio)
            try writer.start()
            writer.startSession(atSourceTime: .zero)
            try reader.start()
            while let sample = try await samples.next() {
                try await sink.append(sample)
            }
            sink.finish()
        } else {
            try writer.start()
            writer.startSession(atSourceTime: .zero)
        }
        let marker = AVMutableMetadataItem()
        marker.identifier = AVMetadataIdentifier(rawValue: key)
        marker.value = NSNumber(value: Int8(0))
        marker.dataType = kCMMetadataBaseDataType_SInt8 as String
        let range = CMTimeRange(start: CMTime(value: 15, timescale: 30), duration: CMTime(value: 1, timescale: 30))
        try await markers.append(AVTimedMetadataGroup(items: [marker], timeRange: range))
        markers.finish()
        for index in 0..<30 {
            var frame = try CVMutablePixelBuffer(attributes)
            try frame.accessUnsafeMutableRawPlaneBytes { planes in
                let plane = planes[0]
                let bitmap = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
                let context = try #require(CGContext(data: plane.bytes.baseAddress, width: 320, height: 240,
                    bitsPerComponent: 8, bytesPerRow: plane.properties.bytesPerRow, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: bitmap))
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: 320, height: 240))
                context.setFillColor(CGColor(gray: 1, alpha: 1))
                context.fill(CGRect(x: index * 8, y: 0, width: 64, height: 240))
                if index == 15 {
                    let image = try #require(context.makeImage())
                    let target = try #require(CGImageDestinationCreateWithURL(jpeg as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
                    CGImageDestinationAddImage(target, image, [kCGImagePropertyMakerAppleDictionary: ["17": id]] as CFDictionary)
                    try #require(CGImageDestinationFinalize(target))
                }
            }
            try await frames.append(CVReadOnlyPixelBuffer(frame), with: CMTime(value: Int64(index), timescale: 30))
        }
        frames.finish()
        await writer.finishWriting()
        try #require(writer.status == .completed)
    }
}

// Stand in for picker selection only. PhotoKit reads the real local pair.
final class LivePhotoTestProvider: NSItemProvider {
    let photo: PHLivePhoto

    init(_ photo: PHLivePhoto) {
        self.photo = photo
        super.init()
    }

    override func canLoadObject(ofClass aClass: any NSItemProviderReading.Type) -> Bool {
        aClass == PHLivePhoto.self
    }

    override func loadObject(ofClass aClass: any NSItemProviderReading.Type,
                             completionHandler: @escaping @Sendable ((any NSItemProviderReading)?, Error?) -> Void) -> Progress {
        completionHandler(photo, nil)
        return Progress(totalUnitCount: 1)
    }
}
#endif
