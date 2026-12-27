import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// The picker can retain an item after dismissal. Revoke access to its bytes separately.
@MainActor
final class ExportItem: Identifiable, Transferable {
    nonisolated let id: Int
    nonisolated let filename: String
    let imported: Bool
    private var revoked = false
    var mayExport: Bool { !revoked && authorized() }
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
        filename = "Sample-\(id).png"
        imported = false
        self.data = data
        hasGPS = metadata[kCGImagePropertyGPSDictionary] != nil
        let tiff = metadata[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        hasCamera = tiff?[kCGImagePropertyTIFFMake] != nil || tiff?[kCGImagePropertyTIFFModel] != nil
    }

    init(id: Int, name: String, authorized: @escaping @MainActor () -> Bool) {
        self.id = id
        filename = name
        imported = true
        hasGPS = false
        hasCamera = false
        self.authorized = authorized
    }

    nonisolated static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            try await item.original()
        }
        .suggestedFileName { $0.filename }
    }

    func original() throws -> Data {
        guard mayExport, let data else { throw CancellationError() }
        return data
    }

    func revoke() { revoked = true; data = nil }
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
    private(set) var export: OriginalExport?
    var exportingFiles = false
    private(set) var preparing: Task<Void, Never>?
    var includesMedia: Bool { files.contains(where: \.imported) }

    func confirm(library: SampleLibrary) {
        guard !files.isEmpty, library.isUnlocked, preparing == nil, export == nil else { return }
        guard includesMedia else { presenting = true; return }
        preparing = Task {
            do {
                let result = try await OriginalExport.prepare(files, library: library)
                try Task.checkCancellation()
                guard library.isUnlocked else { throw StoreError.locked }
                export = result
                exportingFiles = true
                preparing = nil
            } catch {
                if !Task.isCancelled { complete(.failure(error)) }
            }
        }
    }

    func review(_ selection: [Int], originals: [Int: Data], in library: SampleLibrary) {
        let eligible = library.isRescue ? library.catalog.samples : library.samples
        guard library.isUnlocked, Set(selection).isSubset(of: Set(eligible)) else {
            clear()
            outcome = .unavailable
            return
        }
        var metadata = library.media
        var reviewed = selection
        if selection.count == 1, let id = selection.first, let part = library.survivingPart(of: id) {
            // Only an individual Live Photo can be reviewed as a single surviving file.
            metadata[part]?.motionID = nil
            reviewed = [part]
        }
        review(reviewed, originals: originals, media: metadata, hide: library.hideFilenames) {
            [weak source = library] in source?.isUnlocked == true
        }
    }

    func review(_ selection: [Int], originals: [Int: Data], media: [Int: MediaMetadata] = [:], hide: Bool = false,
                authorized: @escaping @MainActor () -> Bool = { true }) {
        clear()
        let ids = selection.flatMap { id in media[id]?.motionID.map { [id, $0] } ?? [id] }
        var names = Set(ids.filter { $0 <= 12 }.map { "sample-\($0).png" })
        let items = ids.compactMap { id -> ExportItem? in
            guard id > 12 else { return ExportItem(id: id, data: originals[id], authorized: authorized) }
            guard let info = media[id], info.valid else { return nil }
            var name = info.name
            if hide || name.hasPrefix(".") || names.contains(name.lowercased()) {
                let ext = (info.name as NSString).pathExtension
                let suffix = ext.isEmpty || ext.utf8.count > 32 ? "" : "." + ext
                name = "Item-\(id)" + suffix
                while names.contains(name.lowercased()) { name = "_" + name }
            }
            names.insert(name.lowercased())
            return ExportItem(id: id, name: name, authorized: authorized)
        }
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
        preparing?.cancel()
        preparing = nil
        exportingFiles = false
        export?.discard()
        export = nil
        presenting = false
        files.forEach { $0.revoke() }
        files = []
    }
}

struct ExportReview: View {
    let ids: [Int]
    let library: SampleLibrary
    let lock: () -> Void
    let close: () -> Void

    @Environment(\.scenePhase) private var phase
    @State private var session = ExportSession()
    @State private var attempt = 0

    private var survivingPart: Int? {
        guard ids.count == 1, let id = ids.first else { return nil }
        return library.survivingPart(of: id)
    }

    var partialExportNotice: String? {
        guard let part = survivingPart else { return nil }
        return part == ids.first ? "Motion is unavailable. Only the still image will be exported." :
            "The still image is unavailable. Only the motion video will be exported. It may include recorded sound."
    }

    var body: some View {
        @Bindable var session = session
        VStack(spacing: 0) {
            VaultToolbar {
                RoundButton(name: "Close", icon: "x", action: leave)
                Spacer()
                RoundButton(name: "Lock now", icon: "lock-simple") {
                    session.clear()
                    lock()
                }
            }
            VaultPage {
                if let outcome = session.outcome {
                    result(outcome)
                } else if session.files.isEmpty {
                    ProgressView("Checking originals…")
                } else {
                    review
                }
            }
        }
        .foregroundStyle(Color.ink).font(.dm(15)).buttonStyle(.plain)
        .task(id: attempt) {
            var originals: [Int: Data] = [:]
            for id in ids where id <= 12 {
                guard !Task.isCancelled, let bytes = try? await library.original(id) else { break }
                originals[id] = bytes
            }
            guard !Task.isCancelled, !library.lengths.isEmpty else { return }
            session.review(ids, originals: originals, in: library)
        }
        .onDisappear(perform: session.clear)
        .onChange(of: phase) { _, phase in
            if phase == .background { session.clear() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            session.clear()
        }
        .background {
            if session.includesMedia {
                Color.clear.fileExporter(isPresented: $session.exportingFiles, items: session.export?.files ?? [],
                                         contentTypes: [.data], onCompletion: session.complete, onCancellation: session.cancel)
            } else {
                Color.clear.fileExporter(isPresented: $session.presenting, items: session.files, contentTypes: [.png],
                                         onCompletion: session.complete, onCancellation: session.cancel)
            }
        }
    }

    private func leave() {
        session.clear()
        close()
    }

    @ViewBuilder private var review: some View {
        PageTitle(text: "review export.", face: "focused")
        Text(session.files.count == 1 ? "1 original" : "\(session.files.count) originals")
            .foregroundStyle(Color.secondaryInk)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
        if let partialExportNotice {
            Text(partialExportNotice)
                .font(.dm(15, .semibold)).padding(.top, 12)
        }
        ReviewList(count: session.files.count) {
            ForEach(session.files) { file in
                HStack(spacing: 12) {
                    if let data = file.data, let image = UIImage(data: data) {
                        Image(uiImage: image).resizable().scaledToFit().frame(width: 54, height: 54)
                            .clipShape(.rect(cornerRadius: 10)).accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(file.filename).font(.dm(15, .semibold))
                        Text(survivingPart == file.id ? (file.id == ids.first ? "Still image" : "Motion video") :
                             library.media[file.id]?.kind ?? (file.id == 3 ? "Video poster only · PNG" : "Synthetic photo · PNG"))
                            .font(.dm(13)).foregroundStyle(Color.secondaryInk)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(12).background(.white, in: .rect(cornerRadius: 7))
            }
        }
        .clipShape(.rect(cornerRadius: 22)).padding(.vertical, 16)
        VStack(alignment: .leading, spacing: 8) {
            Text("What leaves Vault").font(.dm(17, .semibold))
                .accessibilityAddTraits(.isHeader)
            Text("The names above are suggestions for Files. Each copy keeps the original bytes and all embedded metadata.")
            if session.files.count > ids.count {
                Text("Each Live Photo exports as two files, a still image and a video that may include sound.")
            }
            if session.includesMedia {
                Text("Imported originals may include GPS location, camera details and other private metadata.")
            } else {
                Text(session.files.contains(where: \.hasGPS) ? "GPS location included." : "No GPS tags detected.")
                Text(session.files.contains(where: \.hasCamera) ? "Camera make or model included." : "No camera make or model detected.")
            }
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
        if session.preparing != nil { ProgressView("Preparing originals…") }
        Button(survivingPart == nil ? "Export to Files" : "Export surviving file") { session.confirm(library: library) }
            .buttonStyle(VaultActionStyle()).accessibilityIdentifier("export.commit")
            .disabled(session.files.isEmpty || session.presenting || session.preparing != nil || session.export != nil)
        Button("Cancel", action: leave)
            .buttonStyle(VaultTextActionStyle()).accessibilityIdentifier("export.cancel")
    }

    @ViewBuilder private func result(_ outcome: ExportSession.Outcome) -> some View {
        Spacer(minLength: 16)
        PageTitle(text: outcome.rawValue, face: outcome == .saved ? "happy" : "unsure")
        let detail = switch outcome {
        case .saved: "Files saved the copies outside Vault. Locking Vault won’t protect them."
        case .canceled: "You canceled the export in Files."
        case .failed: "Check the destination for partial copies and available space before trying again."
        case .unavailable: "A selected original couldn’t be read. Go back and choose another item."
        }
        Text(detail + " Your vault originals are unchanged.")
            .foregroundStyle(Color.secondaryInk).padding(.top, 16)
        Spacer(minLength: 16)
        if outcome == .failed || outcome == .canceled {
            Button("Review again") { attempt += 1 }
                .buttonStyle(VaultActionStyle()).accessibilityIdentifier("export.retry")
        }
        Button("Done", action: leave)
            .buttonStyle(VaultActionStyle(light: outcome == .failed || outcome == .canceled))
            .padding(.top, 8).accessibilityIdentifier("export.done")
    }
}
