import AVKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension MediaMetadata {
    var kind: String {
        let category = motionID != nil ? "Live Photo" : isImage ? "Photo" : isVideo ? "Video" : "File"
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
    @State private var unavailable = false
    @State private var motionFailed = false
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
                    } else if let image {
                        Image(decorative: image, scale: 1).resizable()
                            .aspectRatio(contentMode: viewing ? .fit : .fill)
                            .accessibilityElement().accessibilityLabel(library.displayName(id))
                    } else if unavailable || media?.isImage == false {
                        details(length: length)
                    } else {
                        ProgressView()
                    }
                }
            }
            .overlay(alignment: .topLeading) {
                if let motion = media?.motionID, movie == nil, !compact {
                    if viewing {
                        Button {
                            guard let length = library.lengths[motion], let type = library.media[motion]?.movieType,
                                  phase == .active, library.isUnlocked else { motionFailed = true; return }
                            movie = MoviePlayback(library: library, id: motion, length: length, type: type)
                            movie?.player.play()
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
            .clipped()
            .task(id: viewing) {
                clear()
                guard let length = library.lengths[id], media?.isImage != false else { return }
                let result = try? await PhotoDecoder.shared.preview(library: library, id: id,
                                                                  length: length, viewing: viewing)
                guard !Task.isCancelled, library.isUnlocked else { return }
                image = result
                unavailable = result == nil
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
        let playable = viewing && video && !unavailable && length > 0 && media?.movieType != nil
        return VStack(spacing: 6) {
            if playable {
                Button {
                    guard let type = media?.movieType, phase == .active, library.isUnlocked else { return }
                    movie = MoviePlayback(library: library, id: id, length: length, type: type)
                    movie?.player.play()
                } label: {
                    Image("icon-play-circle").resizable().frame(width: 56, height: 56)
                }
                .accessibilityLabel("Play video")
            } else {
                Image(video ? "icon-play-circle" : "icon-file")
                    .resizable().scaledToFit().frame(maxWidth: 32, maxHeight: 32)
                    .accessibilityHidden(true)
            }
            if !compact {
                Text(viewing || library.hideFilenames ? media?.kind ?? "Photo" : library.displayName(id))
                    .lineLimit(2).truncationMode(.middle).font(.dm(viewing ? 16 : 12, .medium))
            }
            if viewing {
                Text(library.displaySize(id)).font(.dm(13)).foregroundStyle(Color.secondaryInk)
                if !playable {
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
        unavailable = false
        motionFailed = false
    }
}

// Serial admission also bounds compressed data while the actor awaits authenticated reads.
private actor PhotoDecoder {
    static let shared = PhotoDecoder()
    private var busy = false
    private var queue: [CheckedContinuation<Void, Never>] = []

    func preview(library: SampleLibrary, id: Int, length: UInt64, viewing: Bool) async throws -> CGImage? {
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

private extension MediaMetadata {
    var movieType: UTType? {
        guard let type = UTType(typeIdentifier), type == .mpeg4Movie || type == .quickTimeMovie else { return nil }
        return type
    }
}

private struct MoviePlayer: UIViewControllerRepresentable {
    let player: AVPlayer
    let playing: Bool

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let view = AVPlayerViewController()
        view.allowsPictureInPicturePlayback = false
        view.allowsVideoFrameAnalysis = false
        view.updatesNowPlayingInfoCenter = false
        view.player = player
        return view
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        controller.view.accessibilityIdentifier = playing ? "viewer.playing" : "viewer.paused"
    }
}

// Delegate callbacks and teardown share the main queue. The store performs disk I/O on its actor.
@MainActor
private final class MoviePlayback: NSObject, @preconcurrency AVAssetResourceLoaderDelegate {
    let player = AVPlayer()
    let item: AVPlayerItem
    private let library: SampleLibrary
    private let id: Int
    private let length: UInt64
    private let type: UTType
    private let asset: AVURLAsset
    private var requests: [ObjectIdentifier: Task<Void, Never>] = [:]

    init(library: SampleLibrary, id: Int, length: UInt64, type: UTType) {
        self.library = library
        self.id = id
        self.length = length
        self.type = type
        let url = URL(string: "vault-media://local/\(UUID().uuidString)")!
        asset = AVURLAsset(url: url, options: [
            AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue,
            AVURLAssetOverrideMIMETypeKey: type == .mpeg4Movie ? "video/mp4" : "video/quicktime"
        ])
        item = AVPlayerItem(asset: asset)
        super.init()
        asset.resourceLoader.setDelegate(self, queue: .main)
        player.allowsExternalPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        player.replaceCurrentItem(with: item)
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
        guard request.request.url == asset.url, library.isUnlocked, player.currentItem != nil else { return false }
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
                    let bytes = try await library.read(id, range: offset..<next)
                    guard !request.isCancelled, !request.isFinished, !Task.isCancelled else { return }
                    guard library.isUnlocked else { throw CancellationError() }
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
