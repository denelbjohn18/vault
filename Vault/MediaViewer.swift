import AVKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension MediaMetadata {
    var isAudio: Bool { UTType(typeIdentifier)?.conforms(to: .audio) == true }
    var isPDF: Bool { typeIdentifier == UTType.pdf.identifier }
    var isPlainText: Bool { UTType(typeIdentifier)?.conforms(to: .plainText) == true }

    // A fixed list keeps playlists and formats with external references out of the player.
    var playbackType: UTType? {
        guard let type = UTType(typeIdentifier) else { return nil }
        switch type {
        case .mpeg4Movie, .quickTimeMovie, .mp3, .mpeg4Audio, .wav: return type
        default: return type.identifier == "com.apple.m4v-video" ? type : nil
        }
    }

    var kind: String {
        let category: String
        if motionID != nil { category = "Live Photo" }
        else if isImage { category = "Photo" }
        else if isVideo { category = "Video" }
        else if isAudio { category = "Audio" }
        else if isPDF { category = "Document" }
        else { category = "File" }
        guard let format = UTType(typeIdentifier)?.preferredFilenameExtension else { return category }
        return "\(category) · \(format.uppercased())"
    }
}

struct MediaPreview: View {
    let library: SampleLibrary
    let id: Int
    var mode: ContentMode = .fit
    var viewing = false
    var compact = false
    @State private var image: CGImage?
    @State private var textPreview: String?
    @State private var unavailable = false
    @State private var motionFailed = false
    @State private var soundAvailable: Bool?
    @State private var muted = false
    @State private var movie: MoviePlayback?
    @State private var playing = false
    @Environment(\.scenePhase) private var phase

    private var media: MediaMetadata? { library.media[id] }

    var body: some View {
        Color.white.aspectRatio(1, contentMode: mode)
            .overlay {
                if let length = library.lengths[id], library.isUnlocked {
                    if let movie, viewing {
                        MoviePlayer(player: movie.player, playing: playing)
                            .onReceive(NotificationCenter.default.publisher(
                                for: AVPlayerItem.didPlayToEndTimeNotification, object: movie.item
                            ).receive(on: DispatchQueue.main)) { _ in
                                if media?.motionID != nil { stopPlayback() }
                            }
                            .onReceive(movie.player.publisher(for: \.timeControlStatus).receive(on: DispatchQueue.main)) {
                                playing = $0 == .playing
                            }
                            .onReceive(movie.item.publisher(for: \.status).receive(on: DispatchQueue.main)) {
                                if $0 == .failed { failed() }
                            }
                            .onReceive(NotificationCenter.default.publisher(
                                for: AVPlayerItem.failedToPlayToEndTimeNotification, object: movie.item
                            ).receive(on: DispatchQueue.main)) { _ in failed() }
                    } else if let textPreview, viewing {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Text preview").font(.dm(13, .semibold)).foregroundStyle(Color.secondaryInk)
                            ScrollView {
                                Text(verbatim: textPreview).font(.dm(15))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }.padding(16)
                    } else if let image {
                        Image(decorative: image, scale: 1).resizable()
                            .aspectRatio(contentMode: viewing ? .fit : .fill)
                            .accessibilityElement().accessibilityLabel(library.displayName(id))
                            .overlay(alignment: .bottomTrailing) {
                                if media?.isPDF == true {
                                    Text("Page 1").font(.dm(12, .medium)).foregroundStyle(.white)
                                        .padding(7).background(.black.opacity(0.7), in: Capsule()).padding(8)
                                }
                            }
                    } else if unavailable || media?.isImage == false {
                        details(length: length)
                    } else {
                        ProgressView()
                    }
                }
            }
            .overlay(alignment: .topLeading) {
                if let motion = media?.motionID, !library.unavailable.contains(motion), movie == nil, !compact {
                    if viewing {
                        Button {
                            guard let length = library.lengths[motion], let type = library.media[motion]?.playbackType,
                                  phase == .active, library.isUnlocked else { motionFailed = true; return }
                            let playback = MoviePlayback(library: library, id: motion, length: length, type: type)
                            playback.player.isMuted = muted
                            movie = playback
                            playback.player.play()
                        } label: {
                            Label(motionFailed ? "Motion unavailable" : "Play Live Photo", systemImage: "livephoto")
                                .font(.dm(13, .medium)).foregroundStyle(.white)
                                .padding(12).background(.black.opacity(0.7), in: Capsule())
                        }
                        .accessibilityIdentifier("viewer.live")
                        .disabled(motionFailed)
                        .padding(8)
                    } else {
                        Image(systemName: "livephoto").foregroundStyle(.white)
                            .padding(5).background(.black.opacity(0.55), in: Circle()).padding(5)
                            .accessibilityHidden(true)
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                if viewing, let motion = media?.motionID, !library.unavailable.contains(motion), !motionFailed {
                    if soundAvailable == false {
                        Text("No audio").font(.dm(13, .medium)).foregroundStyle(.white)
                            .padding(12).background(.black.opacity(0.7), in: Capsule()).padding(8)
                    } else {
                        Button {
                            muted.toggle()
                            movie?.player.isMuted = muted
                        } label: {
                            Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .foregroundStyle(.white).frame(width: 44, height: 44)
                                .background(.black.opacity(0.7), in: Circle())
                        }
                        .accessibilityIdentifier("viewer.live.sound")
                        .accessibilityLabel(muted ? "Unmute Live Photo" : "Mute Live Photo")
                        .padding(8)
                    }
                }
            }
            .clipped()
            .task(id: viewing) {
                clear()
                guard let length = library.lengths[id], library.isUnlocked else { return }
                if viewing, media?.isPlainText == true, length > 0, length <= 64 * 1024 {
                    let data = try? await library.read(id, range: 0..<length)
                    guard !Task.isCancelled, library.isUnlocked else { return }
                    textPreview = data.flatMap { String(data: $0, encoding: .utf8) }
                    return
                }
                let pdf = viewing && media?.isPDF == true
                guard media?.isImage != false || pdf else { return }
                let result = try? await PreviewDecoder.shared.preview(library: library, id: id,
                                                                      length: length, viewing: viewing, pdf: pdf)
                guard !Task.isCancelled, library.isUnlocked else { return }
                image = result
                unavailable = result == nil
                guard viewing, let motion = media?.motionID, !library.unavailable.contains(motion),
                      let length = library.lengths[motion],
                      let type = library.media[motion]?.playbackType, phase == .active else { return }
                let probe = MoviePlayback(library: library, id: motion, length: length, type: type)
                defer { probe.stop() }
                let sound = try? await probe.hasAudio()
                if !Task.isCancelled, library.isUnlocked { soundAvailable = sound }
            }
            .onChange(of: phase) { _, phase in if phase != .active { stopPlayback() } }
            .onReceive(NotificationCenter.default.publisher(
                for: UIApplication.protectedDataWillBecomeUnavailableNotification
            )) { _ in clear() }
            .onChange(of: library.lengths[id]) { _, length in if length == nil { clear() } }
            .onDisappear(perform: clear)
    }

    private func details(length: UInt64) -> some View {
        let video = media?.isVideo == true
        let audio = media?.isAudio == true
        let missing = library.unavailable.contains(id)
        let playable = viewing && !missing && !unavailable && length > 0 && media?.playbackType != nil
        return VStack(spacing: 6) {
            if playable {
                Button {
                    guard let type = media?.playbackType, phase == .active, library.isUnlocked else { return }
                    movie = MoviePlayback(library: library, id: id, length: length, type: type)
                    movie?.player.play()
                } label: {
                    Image("icon-play-circle").resizable().frame(width: 56, height: 56)
                }
                .accessibilityLabel(audio ? "Play audio" : "Play video")
            } else {
                Image(video || audio ? "icon-play-circle" : "icon-file")
                    .resizable().scaledToFit().frame(maxWidth: 32, maxHeight: 32)
                    .accessibilityHidden(true)
            }
            if !compact {
                Text(viewing || library.hideFilenames ? media?.kind ?? "Photo" : library.displayName(id))
                    .lineLimit(2).truncationMode(.middle).font(.dm(viewing ? 16 : 12, .medium))
            }
            if viewing {
                Text(library.displaySize(id)).font(.dm(13)).foregroundStyle(Color.secondaryInk)
                if missing {
                    Text("Original unavailable. Check an earlier backup.").font(.dm(14))
                } else if !playable {
                    Text("Preview unavailable. Choose Share to export the original.")
                        .font(.dm(14)).padding(.top, 6)
                }
            }
        }
        .padding(8).multilineTextAlignment(.center)
    }

    private func failed() {
        stopPlayback()
        if media?.motionID != nil { motionFailed = true } else { unavailable = true }
    }

    private func stopPlayback() {
        playing = false
        movie?.stop()
        movie = nil
    }

    private func clear() {
        stopPlayback()
        image = nil
        textPreview = nil
        unavailable = false
        motionFailed = false
        soundAvailable = nil
        muted = false
    }
}

// Serial admission also bounds compressed data while the actor awaits authenticated reads.
actor PreviewDecoder {
    static let shared = PreviewDecoder()
    private var busy = false
    private var queue: [CheckedContinuation<Void, Never>] = []

    // Render a single page in memory. No document URLs, annotations or actions are opened.
    private static func firstPage(_ bytes: Data) -> CGImage? {
        guard bytes.starts(with: "%PDF-".utf8), let provider = CGDataProvider(data: bytes as CFData),
              let document = CGPDFDocument(provider), !document.isEncrypted,
              let page = document.page(at: 1) else { return nil }
        let box = page.getBoxRect(.cropBox)
        guard box.width.isFinite, box.height.isFinite, box.minX.isFinite, box.minY.isFinite,
              (1...100_000).contains(box.width), (1...100_000).contains(box.height) else { return nil }
        let portrait = page.rotationAngle % 180 == 0
        let scale = 1536 / max(box.width, box.height)
        let width = max(1, Int((portrait ? box.width : box.height) * scale))
        let height = max(1, Int((portrait ? box.height : box.width) * scale))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(rect)
        context.concatenate(page.getDrawingTransform(.cropBox, rect: rect, rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        return context.makeImage()
    }

    func preview(library: SampleLibrary, id: Int, length: UInt64, viewing: Bool, pdf: Bool) async throws -> CGImage? {
        guard length > 0, length <= (viewing ? 24 : 8) * 1024 * 1024 else { return nil }
        if busy { await withCheckedContinuation { queue.append($0) } }
        busy = true
        defer {
            if queue.isEmpty { busy = false }
            else { queue.removeFirst().resume() }
        }

        try Task.checkCancellation()
        var bytes = Data(capacity: Int(length))
        var offset: UInt64 = 0
        while offset < length {
            let end = min(length, offset + UInt64(StreamResource.chunkSize))
            bytes.append(try await library.read(id, range: offset..<end))
            try Task.checkCancellation()
            offset = end
        }
        if pdf { return Self.firstPage(bytes) }
        return autoreleasepool {
            let formats: [UTType] = [.jpeg, .png, .heic, .heif, .gif, .webP, .tiff]
            guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
                  let type = CGImageSourceGetType(source) as String?, formats.contains(where: { $0.identifier == type }),
                  CGImageSourceGetStatus(source) == .statusComplete,
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  width > 0, height > 0, width <= 50_000_000 / height else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: viewing ? 2048 : 320
            ] as CFDictionary)
        }
    }
}

struct MoviePlayer: UIViewControllerRepresentable {
    let player: AVPlayer
    let playing: Bool?

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let view = AVPlayerViewController()
        view.allowsPictureInPicturePlayback = false
        view.allowsVideoFrameAnalysis = false
        view.updatesNowPlayingInfoCenter = false
        view.player = player
        return view
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        controller.view.accessibilityIdentifier = playing.map { $0 ? "viewer.playing" : "viewer.paused" } ?? "camera.preview"
    }
}

// Delegate callbacks and teardown share the main queue. The store performs disk I/O on its actor.
@MainActor
final class MoviePlayback: NSObject, @preconcurrency AVAssetResourceLoaderDelegate {
    let player = AVPlayer()
    let item: AVPlayerItem
    private let authorized: () -> Bool
    private let read: (Range<UInt64>) async throws -> Data
    private let length: UInt64
    private let type: UTType
    private let asset: AVURLAsset
    private var requests: [ObjectIdentifier: Task<Void, Never>] = [:]

    convenience init(library: SampleLibrary, id: Int, length: UInt64, type: UTType) {
        self.init(length: length, type: type, authorized: { library.isUnlocked }) { range in
            try await library.read(id, range: range)
        }
    }

    convenience init(capture: MediaSource, authorized: @escaping () -> Bool) throws {
        guard capture.metadata.isVideo, let type = capture.metadata.playbackType else { throw CameraError.failed }
        self.init(length: capture.length, type: type, authorized: authorized) { range in
            try await capture.readPreview(range)
        }
    }

    private init(length: UInt64, type: UTType, authorized: @escaping () -> Bool,
                 read: @escaping (Range<UInt64>) async throws -> Data) {
        self.authorized = authorized
        self.read = read
        self.length = length
        self.type = type
        let url = URL(string: "vault-media://local/\(UUID().uuidString)")!
        asset = AVURLAsset(url: url, options: [
            AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue,
            AVURLAssetOverrideMIMETypeKey: type.preferredMIMEType ?? "application/octet-stream"
        ])
        item = AVPlayerItem(asset: asset)
        super.init()
        asset.resourceLoader.setDelegate(self, queue: .main)
        player.allowsExternalPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        player.replaceCurrentItem(with: item)
    }

    func hasAudio() async throws -> Bool {
        guard authorized(), player.currentItem != nil else { throw StoreError.locked }
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        guard authorized(), player.currentItem != nil else { throw StoreError.locked }
        return !tracks.isEmpty
    }

    func checkRecording(sound: Bool) async throws {
        let video = try await asset.loadTracks(withMediaType: .video)
        guard !video.isEmpty, try await hasAudio() == sound else { throw CameraError.failed }
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        asset.resourceLoader.setDelegate(nil, queue: nil)
        asset.cancelLoading()
        for task in requests.values { task.cancel() }
        requests.removeAll()
    }

    func resourceLoader(_ loader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest) -> Bool {
        guard request.request.url == asset.url, authorized(), player.currentItem != nil else { return false }
        if let info = request.contentInformationRequest {
            guard info.allowedContentTypes?.contains(type.identifier) != false else { return false }
            info.contentType = type.identifier
            info.contentLength = Int64(length)
            info.isByteRangeAccessSupported = true
            info.isEntireLengthAvailableOnDemand = true
        }
        guard let data = request.dataRequest else {
            request.finishLoading()
            return true
        }
        guard let start = UInt64(exactly: data.requestedOffset), start <= length,
              let current = UInt64(exactly: data.currentOffset), current >= start else { return false }
        var end = length
        if !data.requestsAllDataToEndOfResource {
            guard let count = UInt64(exactly: data.requestedLength) else { return false }
            end = start + min(count, length - start)
        }
        guard current <= end else { return false }
        let key = ObjectIdentifier(request)
        requests[key] = Task {
            defer { requests[key] = nil }
            do {
                var offset = current
                while offset < end {
                    guard !request.isCancelled, !request.isFinished, !Task.isCancelled else { return }
                    let next = min(end, offset + UInt64(StreamResource.chunkSize))
                    let bytes = try await read(offset..<next)
                    guard !request.isCancelled, !request.isFinished, !Task.isCancelled else { return }
                    guard authorized() else { throw CancellationError() }
                    data.respond(with: bytes)
                    offset = next
                }
                if !request.isCancelled && !request.isFinished { request.finishLoading() }
            } catch {
                if !request.isCancelled && !request.isFinished { request.finishLoading(with: error) }
            }
        }
        return true
    }

    func resourceLoader(_ loader: AVAssetResourceLoader, didCancel request: AVAssetResourceLoadingRequest) {
        requests.removeValue(forKey: ObjectIdentifier(request))?.cancel()
    }
}
