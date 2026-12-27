import AVFoundation
import SwiftUI

// Only the preview layer attaches on the main thread. Session changes and blocking starts run here.
private actor RecordingSession {
    nonisolated(unsafe) let session = AVCaptureSession()
    private let output = AVCaptureMovieFileOutput()
    private var closed = false
    private var camera: AVCaptureDevice?
    private var delegate: MovieDelegate?

    func configure(front: Bool, sound: Bool) throws -> String {
        try Task.checkCancellation()
        guard !closed, delegate == nil,
              let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: front ? .front : .back)
        else { throw CameraError.unavailable }
        let input = try AVCaptureDeviceInput(device: device)
        do {
            session.beginConfiguration()
            defer { session.commitConfiguration() }
            session.sessionPreset = .high
            for old in session.inputs { session.removeInput(old) }
            guard session.canAddInput(input) else { throw CameraError.unavailable }
            session.addInput(input)
            if sound {
                guard let mic = AVCaptureDevice.default(for: .audio) else { throw CameraError.unavailable }
                let audio = try AVCaptureDeviceInput(device: mic)
                guard session.canAddInput(audio) else { throw CameraError.unavailable }
                session.addInput(audio)
            }
            if session.outputs.isEmpty {
                guard session.canAddOutput(output) else { throw CameraError.unavailable }
                session.addOutput(output)
            }
        }
        try Task.checkCancellation()
        if !session.isRunning { session.startRunning() }
        guard session.isRunning else { throw CameraError.unavailable }
        camera = device
        return device.uniqueID
    }

    func focus(_ point: CGPoint) {
        guard !closed, let camera, (try? camera.lockForConfiguration()) != nil else { return }
        defer { camera.unlockForConfiguration() }
        if camera.isFocusPointOfInterestSupported && camera.isFocusModeSupported(.autoFocus) {
            camera.focusPointOfInterest = point
            camera.focusMode = .autoFocus
        }
        if camera.isExposurePointOfInterestSupported && camera.isExposureModeSupported(.continuousAutoExposure) {
            camera.exposurePointOfInterest = point
            camera.exposureMode = .continuousAutoExposure
        }
    }

    func torch(_ enabled: Bool) -> Bool {
        guard !closed, let camera, camera.isTorchAvailable,
              camera.isTorchModeSupported(enabled ? .on : .off),
              (try? camera.lockForConfiguration()) != nil else { return false }
        defer { camera.unlockForConfiguration() }
        camera.torchMode = enabled ? .on : .off
        return enabled
    }

    func record(angle: CGFloat, sound: Bool, delegate: MovieDelegate) throws {
        guard !closed, self.delegate == nil, session.isRunning, !session.isInterrupted,
              let connection = output.connection(with: .video),
              connection.isVideoRotationAngleSupported(angle),
              (output.connection(with: .audio) != nil) == sound else { throw CameraError.failed }
        let budget = try RecordingBudget.current(at: delegate.url.deletingLastPathComponent())
        output.maxRecordedFileSize = budget.maximumBytes
        output.minFreeDiskSpaceLimit = budget.minimumFreeBytes
        connection.videoRotationAngle = angle
        self.delegate = delegate
        output.startRecording(to: delegate.url, recordingDelegate: delegate)
    }

    func stop() { if output.isRecording { output.stopRecording() } }

    func close() {
        guard !closed else { return }
        _ = torch(false)
        closed = true
        stop()
        if session.isRunning { session.stopRunning() }
        delegate = nil
    }
}

final class MovieDelegate: NSObject, AVCaptureFileOutputRecordingDelegate, Sendable {
    private let folder: TransferFolder
    let url: URL
    let started: @MainActor @Sendable () -> Void
    let finished: @MainActor @Sendable (Result<CameraRecording?, Error>) -> Void

    init(started: @escaping @MainActor @Sendable () -> Void,
         finished: @escaping @MainActor @Sendable (Result<CameraRecording?, Error>) -> Void) throws {
        folder = try TransferFolder()
        url = folder.url.appending(path: "Capture.mov")
        self.started = started
        self.finished = finished
    }

    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL,
                    from connections: [AVCaptureConnection]) {
        do {
            guard fileURL.standardizedFileURL == url.standardizedFileURL else { throw CameraError.failed }
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
            Task { @MainActor in started() }
        } catch {
            Task { @MainActor in finished(.failure(CameraError.failed)) }
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo fileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        let result = Result<CameraRecording?, Error> {
            guard fileURL.standardizedFileURL == url.standardizedFileURL else { throw CameraError.failed }
            // AVFoundation can finish writing a usable movie at an automatic limit.
            if let warning = error as NSError? {
                guard warning.domain == AVFoundationErrorDomain,
                      warning.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true else {
                    try? FileManager.default.removeItem(at: url)
                    throw CameraError.failed
                }
            }
            return try CameraRecording(movie: url, endedEarly: error != nil)
        }
        Task { @MainActor in finished(result) }
    }
}

private final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    var rotation: AVCaptureDevice.RotationCoordinator?
    var observation: NSKeyValueObservation?
    var focus: ((CGPoint) -> Void)?

    @objc func tapped(_ tap: UITapGestureRecognizer) {
        focus?(preview.captureDevicePointConverted(fromLayerPoint: tap.location(in: self)))
    }
}

private struct Viewfinder: UIViewRepresentable {
    let recorder: RecordingSession
    let device: AVCaptureDevice
    @Binding var rotation: AVCaptureDevice.RotationCoordinator?

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.preview.videoGravity = .resizeAspect
        view.preview.session = recorder.session
        view.focus = { point in Task { await recorder.focus(point) } }
        view.addGestureRecognizer(UITapGestureRecognizer(target: view, action: #selector(PreviewView.tapped)))
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: view.preview)
        view.rotation = coordinator
        view.observation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) {
            [weak view] coordinator, _ in
            let angle = coordinator.videoRotationAngleForHorizonLevelPreview
            Task { @MainActor in
                if let connection = view?.preview.connection, connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
            }
        }
        Task { @MainActor in rotation = coordinator }
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    static func dismantleUIView(_ view: PreviewView, coordinator: ()) {
        view.observation = nil
        view.preview.session = nil
    }
}

struct MovieCamera: View {
    @Environment(VaultSession.self) private var session
    let sound: Bool
    let receive: @MainActor (Result<CameraRecording?, Error>) -> Void
    private enum Phase: Equatable { case preparing, ready, starting, recording(Date), stopping, closed }
    @State private var phase: Phase = .preparing
    @State private var recorder = RecordingSession()
    @State private var device: AVCaptureDevice?
    @State private var rotation: AVCaptureDevice.RotationCoordinator?
    @State private var front = false
    @State private var torch = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let device {
                Viewfinder(recorder: recorder, device: device, rotation: $rotation).id(device.uniqueID)
            }
            VStack {
                HStack {
                    Button("Cancel") { finish(.success(nil)) }.frame(minHeight: 44)
                    Spacer()
                    Label(sound ? "With sound" : "No sound", systemImage: sound ? "mic.fill" : "mic.slash.fill")
                    Spacer()
                    if device?.hasTorch == true {
                        Button {
                            Task { torch = await recorder.torch(!torch) }
                        } label: { Image(systemName: torch ? "flashlight.on.fill" : "flashlight.off.fill").frame(width: 44, height: 44) }
                        .accessibilityLabel(torch ? "Turn off torch" : "Turn on torch")
                    }
                }
                .padding(.horizontal).background(.black.opacity(0.6))
                Spacer()
                if case .recording(let start) = phase {
                    Text(start, style: .timer).monospacedDigit().padding(8).background(.black.opacity(0.7), in: Capsule())
                }
                HStack {
                    Color.clear.frame(width: 48, height: 48)
                    Spacer()
                    if case .recording = phase {
                        Button {
                            phase = .stopping
                            Task { await recorder.stop() }
                        } label: {
                            RoundedRectangle(cornerRadius: 6).fill(.red).frame(width: 30, height: 30)
                                .frame(width: 68, height: 68).overlay(Circle().stroke(.white, lineWidth: 4))
                        }
                        .accessibilityLabel("Stop recording")
                    } else if phase == .ready {
                        Button(action: start) {
                            Circle().fill(.red).frame(width: 56, height: 56)
                                .frame(width: 68, height: 68).overlay(Circle().stroke(.white, lineWidth: 4))
                        }
                        .accessibilityLabel(sound ? "Record with sound" : "Record without sound")
                        .disabled(rotation == nil)
                    } else {
                        ProgressView().tint(.white).frame(width: 68, height: 68)
                    }
                    Spacer()
                    Button {
                        phase = .preparing
                        device = nil
                        rotation = nil
                        front.toggle()
                    } label: { Image(systemName: "camera.rotate").font(.title2).frame(width: 48, height: 48) }
                    .accessibilityLabel("Switch camera")
                    .disabled(phase != .ready)
                }
                .padding().background(.black.opacity(0.6))
            }
            .foregroundStyle(.white).font(.dm(15, .semibold))
        }
        .task(id: front) {
            do {
                torch = await recorder.torch(false)
                let id = try await recorder.configure(front: front, sound: sound)
                guard !Task.isCancelled, phase == .preparing else { return }
                guard let active = AVCaptureDevice(uniqueID: id) else { throw CameraError.unavailable }
                device = active
                phase = .ready
            } catch {
                if !Task.isCancelled { finish(.failure(error)) }
            }
        }
        .onChange(of: phase) { _, state in
            if case .recording = state { session.recordingChanged(true) }
            else { session.recordingChanged(false) }
        }
        .onDisappear {
            session.recordingChanged(false)
            phase = .closed
            Task { await recorder.close() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            finish(.success(nil))
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.wasInterruptedNotification,
                                                         object: recorder.session).receive(on: DispatchQueue.main)) { _ in
            finish(.failure(CameraError.failed))
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.runtimeErrorNotification,
                                                         object: recorder.session).receive(on: DispatchQueue.main)) { _ in
            finish(.failure(CameraError.failed))
        }
    }

    private func start() {
        guard phase == .ready, let rotation else { return }
        phase = .starting
        let angle = rotation.videoRotationAngleForHorizonLevelCapture
        Task {
            do {
                guard phase == .starting else { return }
                let delegate = try MovieDelegate {
                    if phase == .starting { phase = .recording(Date()) }
                } finished: { result in
                    switch phase {
                    case .stopping: finish(result)
                    case .recording, .starting:
                        finish(result.map { recording in
                            guard case .movie(let file, let type, _)? = recording else { return recording }
                            return .movie(file, type, endedEarly: true)
                        })
                    case .closed, .preparing, .ready: break
                    }
                }
                try await recorder.record(angle: angle, sound: sound, delegate: delegate)
            } catch {
                finish(.failure(error))
            }
        }
    }

    private func finish(_ result: Result<CameraRecording?, Error>) {
        guard phase != .closed else { return }
        phase = .closed
        Task { await recorder.close() }
        receive(result)
    }
}
