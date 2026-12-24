import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// The picker can retain an item after dismissal. Revoke access to its bytes separately.
@MainActor
final class ExportItem: Identifiable, Transferable {
    nonisolated let id: Int
    nonisolated var filename: String { "Sample-\(id).png" }
    let hasGPS: Bool
    let hasCamera: Bool
    private(set) var data: Data?

    private let authorized: @MainActor () -> Bool

    init?(id: Int, data: Data?, authorized: @escaping @MainActor () -> Bool = { true }) {
        self.authorized = authorized
        guard (1...12).contains(id), let data,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              CGImageSourceGetStatus(source) == .statusComplete,
              let metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return nil }
        self.id = id
        self.data = data
        hasGPS = metadata[kCGImagePropertyGPSDictionary] != nil
        let tiff = metadata[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        hasCamera = tiff?[kCGImagePropertyTIFFMake] != nil || tiff?[kCGImagePropertyTIFFModel] != nil
    }

    nonisolated static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            try await item.original()
        }
        .suggestedFileName { $0.filename }
    }

    func original() throws -> Data {
        guard authorized(), let data else { throw CancellationError() }
        return data
    }

    func revoke() { data = nil }
}

@MainActor @Observable
final class ExportSession {
    enum Outcome: String {
        case saved = "export complete."
        case canceled = "export canceled."
        case failed = "export incomplete."
        case unavailable = "original unavailable."
    }

    private(set) var files: [ExportItem] = []
    private(set) var outcome: Outcome?
    var presenting = false

    func review(_ ids: [Int], originals: [Int: Data],
                authorized: @escaping @MainActor () -> Bool = { true }) {
        clear()
        let items = ids.compactMap { ExportItem(id: $0, data: originals[$0], authorized: authorized) }
        guard !ids.isEmpty, items.count == ids.count, Set(ids).count == ids.count else {
            outcome = .unavailable
            return
        }
        outcome = nil
        files = items
    }

    func complete(_ result: Result<[URL], Error>) {
        guard !files.isEmpty else { return }
        switch result {
        case .success(let urls): outcome = urls.count == files.count ? .saved : .failed
        case .failure: outcome = .failed
        }
        clear()
    }

    func cancel() {
        guard !files.isEmpty else { return }
        outcome = .canceled
        clear()
    }

    func clear() {
        presenting = false
        files.forEach { $0.revoke() }
        files = []
    }
}

struct ExportReview: View {
    let ids: [Int]
    let library: SampleLibrary
    let close: () -> Void

    @Environment(\.scenePhase) private var phase
    @State private var session = ExportSession()
    @State private var attempt = 0

    var body: some View {
        @Bindable var session = session
        VaultPage {
            RoundButton(name: "Close", icon: "x", action: close)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .trailing)
                .padding(.bottom, 14)
            if let outcome = session.outcome {
                result(outcome)
            } else if session.files.isEmpty {
                ProgressView("Checking originals…")
            } else {
                review
            }
        }
        .foregroundStyle(Color.ink).font(.dm(15)).buttonStyle(.plain)
        .task(id: attempt) {
            var originals: [Int: Data] = [:]
            for id in ids {
                guard !Task.isCancelled, let bytes = try? await library.original(id) else { break }
                originals[id] = bytes
            }
            guard !Task.isCancelled, !library.lengths.isEmpty else { return }
            session.review(ids, originals: originals) { [weak source = library] in source?.isUnlocked == true }
        }
        .onDisappear(perform: session.clear)
        .onChange(of: phase) { _, phase in
            if phase == .background { session.clear() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            session.clear()
        }
        .fileExporter(isPresented: $session.presenting, items: session.files, contentTypes: [.png],
                      onCompletion: session.complete, onCancellation: session.cancel)
    }

    @ViewBuilder private var review: some View {
        PageTitle(text: "review export.", face: "focused")
        Text(ids.count == 1 ? "1 original · PNG" : "\(ids.count) originals · PNG")
            .foregroundStyle(Color.secondaryInk)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
        VStack(spacing: 2) {
            ForEach(session.files) { file in
                HStack(spacing: 12) {
                    if let data = file.data, let image = UIImage(data: data) {
                        Image(uiImage: image).resizable().scaledToFit().frame(width: 54, height: 54)
                            .clipShape(.rect(cornerRadius: 10)).accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(file.filename).font(.dm(15, .semibold))
                        Text(file.id == 3 ? "Video poster only · PNG" : "Synthetic photo · PNG")
                            .font(.dm(13)).foregroundStyle(Color.secondaryInk)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12).background(.white, in: .rect(cornerRadius: 7))
            }
        }
        .clipShape(.rect(cornerRadius: 22)).padding(.vertical, 16)
        VStack(alignment: .leading, spacing: 8) {
            Text("What leaves Vault").font(.dm(17, .semibold))
            Text("The names above are suggestions for Files. Each copy keeps the original bytes and all embedded metadata.")
            Text(session.files.contains(where: \.hasGPS) ? "GPS location included." : "No GPS tags detected.")
            Text(session.files.contains(where: \.hasCamera) ? "Camera make or model included." : "No camera make or model detected.")
            Text("Location removal and smaller copies are unavailable.")
                .foregroundStyle(Color.secondaryInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        HStack(alignment: .top, spacing: 10) {
            Image("icon-warning").resizable().frame(width: 22, height: 22).accessibilityHidden(true)
            Text("Vault won’t encrypt these copies. Anyone with access to the folder can open them. Cloud folders may sync. Choose On My iPhone or On My iPad for a local copy.")
        }
        .font(.dm(14, .medium)).padding(16)
        .background(.white, in: .rect(cornerRadius: 22)).padding(.top, 16)
        Spacer(minLength: 16)
        Button("Export to Files") { session.presenting = true }
            .buttonStyle(VaultActionStyle()).accessibilityIdentifier("export.commit")
            .disabled(session.files.isEmpty || session.presenting)
        Button("Cancel", action: close)
            .font(.dm(14, .medium)).frame(minHeight: 44).accessibilityIdentifier("export.cancel")
    }

    @ViewBuilder private func result(_ outcome: ExportSession.Outcome) -> some View {
        Spacer(minLength: 16)
        PageTitle(text: outcome.rawValue, face: outcome == .saved ? "happy" : "unsure")
        let detail = switch outcome {
        case .saved: "Files saved the copies outside Vault. Locking Vault won’t protect them."
        case .canceled: "You canceled the export in Files."
        case .failed: "Check the destination for partial copies and available space before trying again."
        case .unavailable: "A selected PNG couldn’t be read. Go back and choose another item."
        }
        Text(detail + " Your vault originals are unchanged.")
            .foregroundStyle(Color.secondaryInk).padding(.top, 16)
        Spacer(minLength: 16)
        if outcome == .failed || outcome == .canceled {
            Button("Review again") { attempt += 1 }
                .buttonStyle(VaultActionStyle()).accessibilityIdentifier("export.retry")
        }
        Button("Done", action: close)
            .buttonStyle(VaultActionStyle(light: outcome == .failed || outcome == .canceled))
            .padding(.top, 8).accessibilityIdentifier("export.done")
    }
}
