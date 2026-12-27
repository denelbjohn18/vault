import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

enum CameraError: LocalizedError {
    case unavailable, cameraDenied, microphoneDenied, failed

    var errorDescription: String? {
        switch self {
        case .unavailable: "This camera mode isn’t available on this device."
        case .cameraDenied: "Allow camera access for Vault in Settings to take a photo or record video."
        case .microphoneDenied: "Microphone access is off. Record without sound or allow microphone access for Vault in Settings."
        case .failed: "Vault couldn’t prepare this capture. Check available space and try again. Nothing was saved."
        }
    }
}

enum CameraMode {
    case photo, video, silentVideo

    var type: String { (self == .photo ? UTType.image : .movie).identifier }

    @MainActor func authorize(available: [String], request: (AVMediaType) async -> Bool) async throws {
        try Task.checkCancellation()
        guard available.contains(type) else { throw CameraError.unavailable }
        guard await request(.video) else { throw CameraError.cameraDenied }
        try Task.checkCancellation()
        if self == .video, !(await request(.audio)) { throw CameraError.microphoneDenied }
        try Task.checkCancellation()
    }
}

// A movie stays allocated until its unlinked input closes. Leave room for
// an encrypted copy, two maximum-size catalogs and recording finalization.
struct RecordingBudget {
    let maximumBytes: Int64
    let minimumFreeBytes: Int64

    init(available: UInt64?) throws {
        let margin: UInt64 = 64 << 20
        guard let available, available > margin else { throw InsufficientImportSpace() }
        let half = (available - margin) / 2
        let limit = min(StreamResource.maxLength, half - half / 1024)
        guard limit >= 8 << 20 else { throw InsufficientImportSpace() }
        maximumBytes = Int64(limit)
        minimumFreeBytes = Int64(try ImportSpace.fileBytes(limit) + margin)
    }

    static func current(at directory: URL) throws -> Self {
        // Count only immediately free bytes, even if the OS might reclaim more.
        let bytes = try directory.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity
        return try Self(available: bytes.flatMap(UInt64.init(exactly:)))
    }
}

enum CameraRecording: Sendable {
    case photo(UIImage)
    case movie(FileHandle, UTType, endedEarly: Bool)

    var endedEarly: Bool {
        if case .movie(_, _, let early) = self { return early }
        return false
    }

    init(photo info: [UIImagePickerController.InfoKey: Any]) throws {
        guard info[.mediaType] as? String == UTType.image.identifier,
              let image = info[.originalImage] as? UIImage else { throw CameraError.failed }
        self = .photo(image)
    }

    init(movie url: URL, endedEarly: Bool = false) throws {
        guard url.isFileURL, let type = UTType(filenameExtension: url.pathExtension),
              type == .quickTimeMovie || type == .mpeg4Movie else { throw CameraError.failed }
        var relationship = FileManager.URLRelationship.other
        let temporary = URL.temporaryDirectory.resolvingSymlinksInPath()
        try FileManager.default.getRelationship(&relationship, ofDirectoryAt: temporary,
                                                toItemAt: url.resolvingSymlinksInPath())
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard relationship == .contains, values.isRegularFile == true, values.isSymbolicLink != true
        else { throw CameraError.failed }
        // Pin the recording, then unlink before the first encrypted chunk is written.
        let descriptor = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
        guard descriptor >= 0 else { throw CameraError.failed }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        guard unlink(url.path) == 0, try file.seekToEnd() > 0 else { throw CameraError.failed }
        self = .movie(file, type, endedEarly: endedEarly)
    }

    func discard() {
        if case .movie(let file, _, _) = self { try? file.close() }
    }

    @concurrent func stage(reservation: ImportReservation? = nil,
                           space: ImportSpace = .device) async throws -> MediaSource {
        let suffix = UUID().uuidString.prefix(8)
        switch self {
        case .photo(let image):
            try Task.checkCancellation()
            guard let bytes = image.jpegData(compressionQuality: 1) else { throw CameraError.failed }
            let metadata = MediaMetadata(name: "Photo-\(suffix).jpg", typeIdentifier: UTType.jpeg.identifier)
            return try MediaStaging(reservation: reservation).copy(.legacy(bytes), metadata: metadata)
        case .movie(let file, let type, _):
            var retry = false
            defer { if !retry { discard() } }
            try Task.checkCancellation()
            guard let ext = type.preferredFilenameExtension else { throw CameraError.failed }
            let metadata = MediaMetadata(name: "Video-\(suffix).\(ext)", typeIdentifier: type.identifier)
            do {
                return try MediaStaging(reservation: reservation, space: space).copy(.file(file), metadata: metadata)
            } catch {
                let failure = error as NSError
                guard error is InsufficientImportSpace ||
                        (error as? CocoaError)?.code == .fileWriteOutOfSpace ||
                        (failure.domain == NSPOSIXErrorDomain && failure.code == Int(ENOSPC)) else { throw error }
                try Task.checkCancellation()
                try reservation?.check()
                retry = true
                throw InsufficientImportSpace()
            }
        }
    }
}

struct CameraCapture: View {
    let isUnlocked: () -> Bool
    let reserveImport: () throws -> ImportReservation
    let finish: (Result<MediaSource?, Error>) -> Void
    @State private var mode: CameraMode?
    @State private var work: Task<Void, Never>?
    @State private var finished = false
    @State private var microphoneDenied = false
    @State private var review: MoviePlayback?
    @State private var endedEarly = false
    @State private var clip: MediaSource?
    @State private var pendingMovie: CameraRecording?
    @State private var takeID = UUID()

    var body: some View {
        ZStack {
            if let mode {
                if mode == .photo {
                    CameraPicker(receive: receive).ignoresSafeArea()
                        .disabled(work != nil)
                } else if let pendingMovie {
                    VStack(spacing: 18) {
                        Text("Video not saved yet").font(.dm(22, .bold))
                        Text("There isn’t enough space to encrypt this video. Try again here. Locking, leaving Vault or discarding will erase this unsaved recording.")
                        Button("Retry encryption") {
                            self.pendingMovie = nil
                            receive(.success(pendingMovie))
                        }.buttonStyle(VaultActionStyle())
                        Button("Discard video", role: .destructive, action: cancel)
                    }
                    .multilineTextAlignment(.center).padding()
                } else if let review, let clip {
                    VStack(spacing: 16) {
                        MoviePlayer(player: review.player, playing: nil)
                        Label(mode == .video ? "With sound" : "No sound",
                              systemImage: mode == .video ? "speaker.wave.2" : "speaker.slash")
                        if endedEarly {
                            Text("Recording stopped early. Check the end of the video before importing.")
                                .font(.dm(15, .semibold)).multilineTextAlignment(.center).padding(.horizontal)
                        }
                        Button("Use video") { complete(.success(clip)) }
                            .buttonStyle(VaultActionStyle())
                        HStack(spacing: 42) {
                            Button("Retake") {
                                discardPreview()
                                takeID = UUID()
                            }
                            Button("Cancel", action: cancel)
                        }
                        .frame(minHeight: 44)
                    }
                    .padding(.bottom)
                    .background(Color.appCanvas.ignoresSafeArea())
                } else if work == nil && !finished {
                    let id = takeID
                    MovieCamera(sound: mode == .video) { result in
                        if takeID == id { receive(result) }
                    }
                    .id(id)
                }
            } else {
                VaultPage {
                    Spacer()
                    Illustration(name: "camera")
                    Text("Private camera").font(.dm(26, .bold)).accessibilityAddTraits(.isHeader)
                    Text("Nothing is added to Photos. Recording can stop early to leave space for encryption. Import before leaving Vault. Locking or an interruption can discard an unsaved video.")
                        .font(.dm(15)).multilineTextAlignment(.center).padding()
                    Button("Take photo") { start(.photo) }.buttonStyle(VaultActionStyle())
                    Button("Record video") { start(.video) }.buttonStyle(VaultActionStyle(light: true)).padding(.top, 12)
                    Button("Record without sound") { start(.silentVideo) }
                        .buttonStyle(VaultActionStyle(light: true)).padding(.top, 12)
                    if microphoneDenied {
                        Text(CameraError.microphoneDenied.localizedDescription)
                            .font(.dm(14)).multilineTextAlignment(.center).padding(.top)
                    }
                    Button("Cancel", action: cancel).frame(minHeight: 48)
                    Spacer()
                }.disabled(work != nil)
            }
            if work != nil {
                VStack {
                    ProgressView(mode == nil ? "Checking camera access…" : "Encrypting capture…")
                    Button("Cancel", action: cancel).frame(minHeight: 44)
                }.padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            }
        }
        .onDisappear { work?.cancel(); discardPreview() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            review?.player.pause()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in cancel() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in cancel() }
    }

    private func start(_ choice: CameraMode) {
        guard work == nil, !finished, isUnlocked() else { return }
        work = Task {
            defer { work = nil }
            let available = UIImagePickerController.isSourceTypeAvailable(.camera)
                ? UIImagePickerController.availableMediaTypes(for: .camera) : nil
            do {
                try await choice.authorize(available: available ?? []) { await AVCaptureDevice.requestAccess(for: $0) }
                guard isUnlocked(), !finished else { return }
                mode = choice
            } catch CameraError.microphoneDenied {
                if !Task.isCancelled { microphoneDenied = true }
            } catch {
                if !Task.isCancelled { complete(.failure(error)) }
            }
        }
    }

    private func receive(_ result: Result<CameraRecording?, Error>) {
        guard work == nil, !finished, isUnlocked() else { return }
        switch result {
        case .success(nil): cancel()
        case .failure(let error): complete(.failure(error is InsufficientImportSpace ? error : CameraError.failed))
        case .success(let recording?):
            work = Task {
                defer { work = nil }
                do {
                    let source = try await recording.stage(reservation: reserveImport())
                    try Task.checkCancellation()
                    guard isUnlocked(), !finished else { return }
                    if source.metadata.isVideo {
                        let playback = try MoviePlayback(capture: source, authorized: isUnlocked)
                        do {
                            try await playback.checkRecording(sound: mode == .video)
                            try Task.checkCancellation()
                            guard isUnlocked(), !finished else { throw CancellationError() }
                            endedEarly = recording.endedEarly
                            clip = source
                            review = playback
                        } catch {
                            playback.stop()
                            throw error
                        }
                    } else {
                        complete(.success(source))
                    }
                } catch {
                    if error is InsufficientImportSpace, case .movie = recording,
                       !Task.isCancelled, isUnlocked(), !finished {
                        pendingMovie = recording
                    } else {
                        recording.discard()
                        if !Task.isCancelled { complete(.failure(error is InsufficientImportSpace ? error : CameraError.failed)) }
                    }
                }
            }
        }
    }

    private func discardPreview() {
        pendingMovie?.discard()
        pendingMovie = nil
        review?.stop()
        review = nil
        clip = nil
    }

    private func cancel() {
        work?.cancel()
        complete(.success(nil))
    }

    private func complete(_ result: Result<MediaSource?, Error>) {
        guard !finished else { return }
        finished = true
        discardPreview()
        finish(result)
    }
}

private struct CameraPicker: UIViewControllerRepresentable {
    let receive: (Result<CameraRecording?, Error>) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.image.identifier]
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    @MainActor final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let camera: CameraPicker
        init(_ camera: CameraPicker) { self.camera = camera }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            camera.receive(.success(nil))
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            camera.receive(Result { try CameraRecording(photo: info) })
        }
    }
}
