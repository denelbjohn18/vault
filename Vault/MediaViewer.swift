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
    var immersive = false
    var toggleControls: (() -> Void)?
    var dismissPhoto: (() -> Void)?
    // The pager owns only three full-size still previews and preloads adjacent pages.
    var preparedImage: CGImage?
    var preparesPhotoExternally = false
    var photoPreparationFinished = false
    var zoomChanged: ((Bool) -> Void)?
    @Environment(\.verticalSizeClass) private var verticalSize
    @State private var image: CGImage?
    @State private var imageRevision: UUID?
    @State private var textPreview: String?
    @State private var unavailable = false
    @State private var motionFailed = false
    @State private var soundAvailable: Bool?
    @State private var muted = false
    @State private var movie: MoviePlayback?
    @State private var playing = false
    @Environment(\.scenePhase) private var phase

    private var media: MediaMetadata? { library.media[id] }

    private struct Request: Equatable {
        let viewing: Bool
        let revision: UUID?
    }

    var body: some View {
        let revision = library.thumbnailRevision(id)
        let currentImage = imageRevision == revision ? image : nil
        Group {
            if toggleControls != nil { Color.appCanvas }
            else { Color.white.aspectRatio(1, contentMode: mode) }
        }
            .overlay {
                if let length = library.lengths[id], library.isUnlocked {
                    if let movie, viewing {
                        MoviePlayer(player: movie.player, playing: playing)
                            .padding(.vertical, 8)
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
                        }.padding(16).foregroundStyle(Color.ink).background(.white)
                        .padding(.vertical, 8)
                    } else if let image = currentImage ?? preparedImage, let toggleControls, viewing, media?.isPDF != true {
                        ZoomPhoto(image: image, label: library.displayName(id), toggleControls: toggleControls,
                                  dismissPhoto: dismissPhoto, zoomChanged: zoomChanged)
                    } else if let image = currentImage ?? preparedImage {
                        Image(decorative: image, scale: 1).resizable()
                            .aspectRatio(contentMode: toggleControls != nil ? .fit : .fill)
                            .accessibilityElement().accessibilityLabel(library.displayName(id))
                            .overlay(alignment: .bottomTrailing) {
                                if media?.isPDF == true {
                                    Text("Page 1").font(.dm(12, .medium)).foregroundStyle(.white)
                                        .padding(7).background(.black.opacity(0.7), in: Capsule()).padding(8)
                                }
                            }
                    } else if unavailable || (preparesPhotoExternally && photoPreparationFinished && preparedImage == nil) || media?.isImage == false {
                        details(length: length)
                            .background(.white, in: .rect(cornerRadius: 16))
                            .overlay { if immersive { Color.clear.contentShape(Rectangle()).onTapGesture { toggleControls?() } } }
                    } else {
                        ProgressView().tint(Color.ink)
                    }
                }
            }
            .overlay(alignment: .topLeading) {
                if let motion = media?.motionID, !library.unavailable.contains(motion), movie == nil, !compact, !immersive {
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
                        .padding(.top, 4)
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
                if viewing, !immersive, let motion = media?.motionID, !library.unavailable.contains(motion), !motionFailed {
                    Group {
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
                    }.padding(.top, 4)
                }
            }
            .clipped()
            .task(id: Request(viewing: viewing, revision: revision)) {
                // Keep the neighbor's fitted thumbnail until its larger preview is ready.
                if !viewing || image == nil || imageRevision != revision { clear() }
                guard let length = library.lengths[id], library.isUnlocked else { return }
                if viewing, media?.isPlainText == true, length > 0, length <= 64 * 1024 {
                    let data = try? await library.read(id, range: 0..<length)
                    guard !Task.isCancelled, library.isUnlocked else { return }
                    textPreview = data.flatMap { String(data: $0, encoding: .utf8) }
                    return
                }
                let pdf = viewing && media?.isPDF == true
                guard media?.isImage != false || pdf else { return }
                if !preparesPhotoExternally {
                    let result = try? await PreviewDecoder.shared.preview(library: library, id: id,
                                                                          length: length, viewing: viewing, pdf: pdf)
                    guard !Task.isCancelled, library.isUnlocked, revision == library.thumbnailRevision(id) else { return }
                    image = result
                    imageRevision = revision
                    unavailable = result == nil
                }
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
        .padding(8).multilineTextAlignment(.center).foregroundStyle(Color.ink)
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
        imageRevision = nil
        textPreview = nil
        unavailable = false
        motionFailed = false
        soundAvailable = nil
        muted = false
    }
}

// Let the page view handle horizontal drags until a photo is magnified.
private struct ZoomPhoto: UIViewRepresentable {
    let image: CGImage
    let label: String
    let toggleControls: () -> Void
    let dismissPhoto: (() -> Void)?
    let zoomChanged: ((Bool) -> Void)?

    func makeUIView(context: Context) -> PhotoScrollView { PhotoScrollView() }

    func updateUIView(_ view: PhotoScrollView, context: Context) {
        view.toggleControls = toggleControls
        view.dismissPhoto = dismissPhoto
        view.zoomChanged = zoomChanged
        view.dismissSwipe.isEnabled = dismissPhoto != nil
        view.photo.accessibilityLabel = label
        if view.photo.image?.cgImage !== image {
            view.photo.image = UIImage(cgImage: image)
            view.fit()
        }
    }
}

private final class PhotoScrollView: UIScrollView, UIScrollViewDelegate {
    let photo = UIImageView()
    var toggleControls: (() -> Void)?
    var dismissPhoto: (() -> Void)?
    var zoomChanged: ((Bool) -> Void)?
    private var reportedZoom = false
    let dismissSwipe = UISwipeGestureRecognizer()
    private var viewport = CGSize.zero
    private var visibleImageCenter = CGPoint(x: 0.5, y: 0.5)
    private var reframing = false

    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor(Color.appCanvas)
        delegate = self
        maximumZoomScale = 5
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        photo.isAccessibilityElement = true
        photo.accessibilityIdentifier = "viewer.photo"
        addSubview(photo)
        let single = UITapGestureRecognizer(target: self, action: #selector(toggle))
        let double = UITapGestureRecognizer(target: self, action: #selector(zoomAtTap))
        double.numberOfTapsRequired = 2
        single.require(toFail: double)
        addGestureRecognizer(single)
        addGestureRecognizer(double)
        dismissSwipe.addTarget(self, action: #selector(dismissIfFitted))
        dismissSwipe.direction = .down
        dismissSwipe.isEnabled = false
        addGestureRecognizer(dismissSwipe)
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        let zoom = zoomScale
        let center = visibleImageCenter
        super.layoutSubviews()
        guard !reframing else { return }
        if viewport != bounds.size {
            reframe(zoom: zoom, center: center)
        } else {
            rememberVisibleCenter()
        }
    }

    func fit() {
        reframe(zoom: 1, center: CGPoint(x: 0.5, y: 0.5))
    }

    private func reframe(zoom: CGFloat, center: CGPoint) {
        guard let size = photo.image?.size, bounds.width > 0, bounds.height > 0 else { return }
        reframing = true
        viewport = bounds.size
        setZoomScale(1, animated: false)
        let scale = min(viewport.width / size.width, viewport.height / size.height)
        photo.frame = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
        contentSize = photo.bounds.size
        setZoomScale(min(maximumZoomScale, max(minimumZoomScale, zoom)), animated: false)
        centerPhoto()
        let point = photo.convert(CGPoint(x: photo.bounds.width * center.x,
                                          y: photo.bounds.height * center.y), to: self)
        let minX = -contentInset.left, minY = -contentInset.top
        let maxX = max(minX, contentSize.width - bounds.width + contentInset.right)
        let maxY = max(minY, contentSize.height - bounds.height + contentInset.bottom)
        contentOffset = CGPoint(x: min(maxX, max(minX, point.x - bounds.width / 2)),
                                y: min(maxY, max(minY, point.y - bounds.height / 2)))
        reframing = false
        rememberVisibleCenter()
        reportZoom()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { photo }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        guard !reframing else { return }
        centerPhoto()
        rememberVisibleCenter()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { rememberVisibleCenter() }

    private func rememberVisibleCenter() {
        guard !reframing, bounds.size == viewport, photo.bounds.width > 0, photo.bounds.height > 0 else { return }
        let point = photo.convert(CGPoint(x: bounds.midX, y: bounds.midY), from: self)
        visibleImageCenter = CGPoint(x: min(1, max(0, point.x / photo.bounds.width)),
                                     y: min(1, max(0, point.y / photo.bounds.height)))
    }

    private func centerPhoto() {
        let x = max(0, (bounds.width - contentSize.width) / 2)
        let y = max(0, (bounds.height - contentSize.height) / 2)
        contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
        panGestureRecognizer.isEnabled = zoomScale > 1
        if !reframing { reportZoom() }
    }

    private func reportZoom() {
        let zoomed = zoomScale > 1
        if reportedZoom != zoomed {
            reportedZoom = zoomed
            // Layout can run during a SwiftUI update. Publish only after that update finishes.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.reportedZoom == zoomed else { return }
                self.zoomChanged?(zoomed)
            }
        }
        photo.accessibilityValue = "\(Int((zoomScale * 100).rounded()))%"
    }

    @objc private func dismissIfFitted() {
        if zoomScale == minimumZoomScale { dismissPhoto?() }
    }

    @objc private func toggle() { toggleControls?() }

    @objc private func zoomAtTap(_ tap: UITapGestureRecognizer) {
        let animate = !UIAccessibility.isReduceMotionEnabled
        if zoomScale > 1 {
            setZoomScale(1, animated: animate)
        } else {
            let point = tap.location(in: photo)
            let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                            width: size.width, height: size.height), animated: animate)
        }
    }
}

// Serial admission also bounds compressed data while the actor awaits authenticated reads.
actor PreviewDecoder {
    static let shared = PreviewDecoder()
    private var busy = false
    private var queue: [CheckedContinuation<Void, Never>] = []
    private var preparation: [CheckedContinuation<Void, Never>] = []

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

    @MainActor
    func preview(library: SampleLibrary, id: Int, length: UInt64, viewing: Bool, pdf: Bool,
                 preparing: Bool = false) async throws -> CGImage? {
        guard length > 0, length <= 24 << 20 else { return nil }
        var revision: UUID?
        if !viewing && !pdf {
            guard library.isUnlocked else { throw StoreError.locked }
            guard let key = library.thumbnailRevision(id), library.lengths[id] == length else { return nil }
            if let hit = try library.cachedThumbnail(id, revision: key) { return hit }
            revision = key
        }
        let image = try await decode(library: library, id: id, length: length, viewing: viewing,
                                     pdf: pdf, revision: revision, preparing: preparing)
        try Task.checkCancellation()
        guard library.isUnlocked else { throw StoreError.locked }
        if let revision, library.thumbnailRevision(id) != revision { throw StoreError.unavailable }
        return image
    }

    private func decode(library: SampleLibrary, id: Int, length: UInt64, viewing: Bool,
                        pdf: Bool, revision: UUID?, preparing: Bool) async throws -> CGImage? {
        if busy {
            await withCheckedContinuation {
                if preparing { preparation.append($0) } else { queue.append($0) }
            }
        }
        busy = true
        defer {
            if !queue.isEmpty { queue.removeFirst().resume() }
            else if !preparation.isEmpty { preparation.removeFirst().resume() }
            else { busy = false }
        }

        try Task.checkCancellation()
        // A previous request may have filled the cache while this one waited for admission.
        if let revision, let hit = try await library.cachedThumbnail(id, revision: revision) { return hit }
        if let revision, let bytes = await library.savedThumbnail(id, revision: revision),
           let hit = ThumbnailFiles.decode(bytes) {
            if !preparing { try await library.cacheThumbnail(hit, id: id, revision: revision) }
            return hit
        }
        var bytes = Data(capacity: Int(length))
        var offset: UInt64 = 0
        while offset < length {
            let end = min(length, offset + UInt64(StreamResource.chunkSize))
            bytes.append(try await library.read(id, range: offset..<end))
            try Task.checkCancellation()
            offset = end
        }
        if pdf { return Self.firstPage(bytes) }
        let image: CGImage? = autoreleasepool {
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
        // Publish before resuming the next waiter. The library checks the handle and revision again.
        if let revision, let image {
            if !preparing { try await library.cacheThumbnail(image, id: id, revision: revision) }
            if let data = ThumbnailFiles.encode(image) {
                await library.saveThumbnail(data, id: id, revision: revision)
            }
        }
        return image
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
        guard authorized(), player.currentItem != nil else { throw StoreError.locked }
        let (duration, playable) = try await asset.load(.duration, .isPlayable)
        let video = try await asset.loadTracks(withMediaType: .video)
        try Task.checkCancellation()
        guard playable, duration.isNumeric, duration.seconds > 0, !video.isEmpty,
              try await hasAudio() == sound else { throw CameraError.failed }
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
