import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

enum CameraError: LocalizedError {
    case unavailable, cameraDenied, microphoneDenied, failed

    var errorDescription: String? {
        switch self {
        case .unavailable: "This camera mode isn’t available on this device."
        case .cameraDenied: "Allow camera access for Vault in Settings to take a photo or record video."
        case .microphoneDenied: "Video needs microphone access. Allow it for Vault in Settings, or take a photo instead."
        case .failed: "Vault couldn’t prepare this capture. Check available space and try again. Nothing was saved."
        }
    }
}

enum CameraMode {
    case photo, video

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

enum CameraRecording: Sendable {
    case photo(UIImage)
    case movie(FileHandle, UTType)

    init(mode: CameraMode, info: [UIImagePickerController.InfoKey: Any]) throws {
        guard info[.mediaType] as? String == mode.type else { throw CameraError.failed }
        switch mode {
        case .photo:
            guard let image = info[.originalImage] as? UIImage else { throw CameraError.failed }
            self = .photo(image)
        case .video:
            guard let url = info[.mediaURL] as? URL, url.isFileURL,
                  let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .movie)
            else { throw CameraError.failed }
            var relationship = FileManager.URLRelationship.other
            let temporary = URL.temporaryDirectory.resolvingSymlinksInPath()
            try FileManager.default.getRelationship(&relationship, ofDirectoryAt: temporary,
                                                    toItemAt: url.resolvingSymlinksInPath())
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard relationship == .contains, values.isRegularFile == true, values.isSymbolicLink != true
            else { throw CameraError.failed }
            // Pin the picker’s temporary movie and remove its path before returning from the delegate.
            let file = try? FileHandle(forReadingFrom: url)
            guard unlink(url.path) == 0, let file, try file.seekToEnd() > 0 else { throw CameraError.failed }
            self = .movie(file, type)
        }
    }

    @concurrent func stage() async throws -> MediaSource {
        let suffix = UUID().uuidString.prefix(8)
        switch self {
        case .photo(let image):
            try Task.checkCancellation()
            guard let bytes = image.jpegData(compressionQuality: 1) else { throw CameraError.failed }
            let metadata = MediaMetadata(name: "Photo-\(suffix).jpg", typeIdentifier: UTType.jpeg.identifier)
            return try MediaStaging().copy(.legacy(bytes), metadata: metadata)
        case .movie(let file, let type):
            defer { try? file.close() }
            try Task.checkCancellation()
            guard let ext = type.preferredFilenameExtension else { throw CameraError.failed }
            let metadata = MediaMetadata(name: "Video-\(suffix).\(ext)", typeIdentifier: type.identifier)
            return try MediaStaging().copy(.file(file), metadata: metadata)
        }
    }
}

struct CameraCapture: View {
    let finish: (Result<MediaSource?, Error>) -> Void
    @State private var mode: CameraMode?
    @State private var work: Task<Void, Never>?
    @State private var finished = false

    var body: some View {
        ZStack {
            if let mode {
                CameraPicker(mode: mode, receive: receive).ignoresSafeArea()
                    .disabled(work != nil)
            } else {
                VaultPage {
                    Spacer()
                    Illustration(name: "camera")
                    Text("Private camera").font(.dm(26, .bold)).accessibilityAddTraits(.isHeader)
                    Text("Only video uses the microphone. Nothing is added to Photos. Review and import to keep your capture.")
                        .font(.dm(15)).multilineTextAlignment(.center).padding()
                    Button("Take photo") { start(.photo) }.buttonStyle(VaultActionStyle())
                    Button("Record video") { start(.video) }.buttonStyle(VaultActionStyle(light: true)).padding(.top, 12)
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
        .onDisappear { work?.cancel() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in cancel() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in cancel() }
    }

    private func start(_ choice: CameraMode) {
        guard work == nil, !finished else { return }
        work = Task {
            defer { work = nil }
            let available = UIImagePickerController.isSourceTypeAvailable(.camera)
                ? UIImagePickerController.availableMediaTypes(for: .camera) : nil
            do {
                try await choice.authorize(available: available ?? []) { await AVCaptureDevice.requestAccess(for: $0) }
                mode = choice
            } catch {
                if !Task.isCancelled { complete(.failure(error)) }
            }
        }
    }

    private func receive(_ result: Result<CameraRecording?, Error>) {
        guard work == nil, !finished else { return }
        switch result {
        case .success(nil): cancel()
        case .failure: complete(.failure(CameraError.failed))
        case .success(let recording?):
            work = Task {
                defer { work = nil }
                do {
                    let source = try await recording.stage()
                    if !Task.isCancelled { complete(.success(source)) }
                } catch {
                    if !Task.isCancelled { complete(.failure(CameraError.failed)) }
                }
            }
        }
    }

    private func cancel() {
        work?.cancel()
        complete(.success(nil))
    }

    private func complete(_ result: Result<MediaSource?, Error>) {
        guard !finished else { return }
        finished = true
        finish(result)
    }
}

private struct CameraPicker: UIViewControllerRepresentable {
    let mode: CameraMode
    let receive: (Result<CameraRecording?, Error>) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [mode.type]
        if mode == .video {
            picker.cameraCaptureMode = .video
            picker.videoQuality = .typeHigh
        }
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
            camera.receive(Result { try CameraRecording(mode: camera.mode, info: info) })
        }
    }
}
