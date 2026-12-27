import SwiftUI
import UniformTypeIdentifiers

struct SampleImportView: View {
    let library: SampleLibrary
    let lock: () -> Void
    let saved: (Bool) -> Void
    private var folders: [String] { library.folders.keys.sorted() }
    let close: () -> Void

    private enum Step: Hashable {
        case add, choose, review, paused, saved(Int)
    }

    private enum Source: String {
        case photos = "Photos", files = "Files", folder = "a folder", camera = "Camera", practice = "Bundled samples"
    }

    private let samples = [10, 11, 12, 1, 5, 2, 3, 4, 6, 7, 8, 9]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var step: Step = .add
    @State private var source: Source = .practice
    @State private var pickingPhotos = false
    @State private var pickingFiles = false
    @State private var takingPhoto = false
    @State private var cameraFailure: String?
    @State private var folderProgress: String?
    @State private var tree: FolderImport?
    @State private var request: Source?
    @State private var media: [MediaSource] = []
    @State private var selected: [Int] = []
    @State private var reviewing: [Int] = []
    @State private var destination: String?
    @State private var task: Task<Void, Never>?
    @State private var failure: String?

    private var available: [Int] {
        samples.filter { library.lengths[$0] == nil }
    }

    private var capacity: Int {
        library.remainingCapacity
    }

    private var folderRoot: String? {
        guard let tree, let root = tree.paths.first else { return nil }
        return try? tree.destinations(in: Set(folders), under: destination)[root]
    }

    private var count: String {
        let total = source == .practice ? selected.count : media.count
        return total == 1 ? "1 item" : "\(total) items"
    }

    private func cancel() {
        request = nil
        task?.cancel()
        media = []
        tree = nil
        takingPhoto = false
        selected = []
        reviewing = []
        destination = nil
        step = .add
    }

    private func prepare(_ selection: MediaSelection, from origin: Source) {
        guard request == origin, task == nil else { return }
        request = nil
        folderProgress = nil
        task = Task {
            defer { task = nil }
            do {
                if origin == .folder {
                    guard case .files(let urls) = selection, urls.count == 1 else { throw StoreError.unavailable }
                    let prepared = try await FolderImport.prepare(urls[0], limit: capacity,
                                                                  reservation: library.reserveImport()) { count, total in
                        Task { @MainActor in
                            guard task != nil, step == .add else { return }
                            folderProgress = total.map { "Preparing \(count) of \($0) files…" }
                                ?? "Checking folder · \(count) files found…"
                        }
                    }
                    try Task.checkCancellation()
                    _ = try prepared.destinations(in: Set(folders), under: nil)
                    tree = prepared
                    media = prepared.files
                } else {
                    let sources = try await selection.prepare(limit: capacity, reservation: library.reserveImport())
                    try Task.checkCancellation()
                    guard !sources.isEmpty else { return }
                    guard sources.count <= capacity else { throw StoreError.tooLarge }
                    media = sources
                }
                source = origin
                destination = nil
                step = .review
            } catch {
                guard !Task.isCancelled else { return }
                if error is InsufficientImportSpace {
                    failure = "Not enough space on this device. Free up space or choose fewer items. Nothing was added."
                } else if case StoreError.tooLarge = error {
                    let size = StreamResource.maxLength >> 30
                    let limits = switch origin {
                    case .folder: "Choose fewer folders or shorter paths. A vault holds up to \(LibraryCatalog.folderLimit) folders."
                    case .photos: "A Live Photo uses two files, each up to \(LivePhotoImport.partLimit >> 20) MiB."
                    default: "Each file must be \(size) GiB or smaller."
                    }
                    failure = "Room for \(capacity) more items. \(limits)"
                } else {
                    failure = switch origin {
                    case .folder: "Choose a downloaded folder without links, packages or inaccessible files. Nothing was added."
                    case .photos: "Choose downloaded items. Live Photos need both the image and motion. Nothing was added."
                    default: "Choose downloaded files. Check available space and try again. Nothing was added."
                    }
                }
            }
        }
    }

    private func save() {
        guard task == nil, step == .review || step == .paused else { return }
        var remaining = Set(available)
        let batch = selected.filter { remaining.remove($0) != nil }
        let total = source == .practice ? batch.count : media.count
        guard total > 0 || tree != nil else { return }
        task = Task {
            defer { task = nil }
            do {
                try Task.checkCancellation()
                if source == .practice {
                    try await library.add(batch, to: destination)
                } else if let tree {
                    let root = folderRoot
                    try await library.importFolder(tree, to: destination)
                    destination = root
                } else {
                    try await library.importMedia(media, to: destination)
                }
                media = []
                tree = nil
                saved(source == .folder)
                step = .saved(total)
            } catch {
                if Task.isCancelled { cancel() }
                else if error is InsufficientImportSpace {
                    failure = error.localizedDescription + (source == .camera ? " Canceling discards unsaved captures." : "")
                } else { failure = "Check free space and retry. Canceling discards unsaved captures." }
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VaultToolbar {
                switch step {
                case .add, .saved:
                    RoundButton(name: "Close", icon: "x", action: close)
                        .accessibilityIdentifier("import.close")
                case .choose, .review, .paused:
                    RoundButton(name: "Back", icon: "caret-left", action: back)
                        .accessibilityIdentifier("import.back")
                }
                Spacer()
                RoundButton(name: "Lock now", icon: "lock-simple") {
                    cancel()
                    lock()
                }
                .accessibilityIdentifier("import.lock")
            }
            VaultPage {
                switch step {
                case .add: sources
                case .choose: picker
                case .review:
                    // The sheet can outlive the unlocked session during dismissal.
                    if library.isUnlocked { review }
                case .paused: paused
                case .saved(let total): complete(total)
                }
            }
        }
        .id(step)
        .disabled(task != nil)
        .overlay {
            if task != nil {
                VStack(spacing: 12) {
                    ProgressView(step == .add ? folderProgress ?? "Preparing files for review…" : "Saving and verifying files…")
                    Button("Cancel import") { task?.cancel() }
                        .buttonStyle(VaultTextActionStyle())
                }
                .padding(22).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
            }
        }
        .sheet(isPresented: $pickingPhotos, onDismiss: { request = nil }) {
            MediaPicker(limit: capacity) { providers in
                pickingPhotos = false
                prepare(.photos(providers), from: .photos)
            }
        }
        .fullScreenCover(isPresented: $takingPhoto, onDismiss: {
            failure = cameraFailure
            cameraFailure = nil
        }) {
            CameraCapture(isUnlocked: { library.isUnlocked }, reserveImport: library.reserveImport) { result in
                guard request == .camera else { return }
                request = nil
                takingPhoto = false
                switch result {
                case .success(let capture?):
                    media = [capture]
                    source = .camera
                    destination = nil
                    step = .review
                case .success(nil): break
                case .failure(let error): cameraFailure = error.localizedDescription
                }
            }
        }
        .fileImporter(isPresented: $pickingFiles, allowedContentTypes: request == .folder ? [.folder] : [.data],
                      allowsMultipleSelection: request != .folder) { result in
            guard let request, request == .files || request == .folder else { return }
            switch result {
            case .success(let urls): prepare(.files(urls), from: request)
            case .failure:
                self.request = nil
                failure = "Files couldn’t open this selection. Try downloaded files on this device."
            }
        } onCancellation: { request = nil }
        .onDisappear { if !takingPhoto { cancel() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in cancel() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in cancel() }
        .alert("Import couldn’t finish", isPresented: Binding(
            get: { failure != nil }, set: { if !$0 { failure = nil } }
        )) {
            Button("OK") {}
        } message: {
            Text(failure ?? "")
        }
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: step == .add ? 36 : 0,
                                         topTrailingRadius: step == .add ? 36 : 0))
        .padding(.top, step == .add ? 19 : 0)
        .background((step == .add ? Color(white: 0.75) : Color.appCanvas).ignoresSafeArea())
        .buttonStyle(.plain)
        .font(.dm(15, .medium))
        .foregroundStyle(Color.ink)
    }

    private func back() {
        switch step {
        case .choose: step = .add
        case .review:
            if source == .practice { step = .choose }
            else { cancel() }
        case .paused: step = .review
        case .add, .saved: close()
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.dm(33, .heavy)).tracking(-0.95)
            .accessibilityAddTraits(.isHeader)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.dm(13)).foregroundStyle(Color.secondaryInk)
            .multilineTextAlignment(.center).padding(.top, 14)
    }

    @ViewBuilder private var sources: some View {
        heading("add items.")
        Button {
            request = .photos
            pickingPhotos = true
        } label: {
            HStack(spacing: 9) {
                Image("icon-plus").resizable().frame(width: 21, height: 21).accessibilityHidden(true)
                Text("Photos and videos")
            }
        }
        .buttonStyle(VaultActionStyle())
        .accessibilityIdentifier("import.media")
        .disabled(capacity == 0)
        .padding(.vertical, 16)

        Button {
            request = .files
            pickingFiles = true
        } label: { row("Files", icon: "file", value: "Individual files") }
        .accessibilityIdentifier("import.files")
        .disabled(capacity == 0)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        Button {
            request = .folder
            pickingFiles = true
        } label: { row("Folder", icon: "folder", value: "Include subfolders") }
        .accessibilityIdentifier("import.folder")
        .disabled(folders.count >= LibraryCatalog.folderLimit)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .padding(.top, 4)
        if capacity == 0 {
            caption("This vault holds \(LibraryCatalog.itemLimit) items. Permanently delete items from Trash to free space.")
        } else {
            caption("Use replaceable copies. Choose downloaded items to stay offline. Photos and Files may fetch cloud items. Each Live Photo counts as one item and keeps both files.")
        }

        Text("Practice import").font(.dm(17, .bold)).padding(.vertical, 18)
            .accessibilityAddTraits(.isHeader)
        Button {
            source = .practice
            destination = nil
            selected = Array(available.prefix(min(2, capacity)))
            step = .choose
        } label: { row("Bundled samples", icon: "images", value: "\(available.count) available") }
        .accessibilityIdentifier("import.photos")
        .disabled(available.isEmpty || capacity == 0)
        .clipShape(RoundedRectangle(cornerRadius: 22))

        Text("Create something new").font(.dm(17, .bold)).padding(.vertical, 18)
            .accessibilityAddTraits(.isHeader)
        Button {
            request = .camera
            takingPhoto = true
        } label: {
            HStack {
                Image("scene-camera").resizable().scaledToFit().frame(width: 94, height: 100)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Private camera").font(.dm(17, .semibold))
                    Text("Photo or video").font(.dm(13)).foregroundStyle(Color.secondaryInk)
                }
                Spacer()
                Image("icon-caret-right").resizable().frame(width: 15, height: 15).accessibilityHidden(true)
            }
            .padding(.horizontal, 15)
            .background(.white, in: RoundedRectangle(cornerRadius: 22))
        }
        .accessibilityIdentifier("import.camera")
        .disabled(capacity == 0)

        Spacer(minLength: 0)
    }

    private func row(_ title: String, icon: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image("icon-\(icon)").resizable().frame(width: 23, height: 23).accessibilityHidden(true)
            let labels = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 10))
            labels {
                Text(title).fixedSize(horizontal: false, vertical: true)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Text(value).font(.dm(13)).foregroundStyle(Color.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image("icon-caret-right").resizable().frame(width: 16, height: 16).accessibilityHidden(true)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 10)
        .frame(minHeight: 62)
        .background(.white, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }

    private func grid(_ ids: [Int]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
            ForEach(ids, id: \.self) { id in
                let checked = selected.contains(id)
                Button {
                    if selected.contains(id) { selected.removeAll { $0 == id } }
                    else { selected.append(id) }
                } label: {
                    Image("sample-\(id)").resizable().aspectRatio(1, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(alignment: .topTrailing) {
                            Circle().fill(checked ? Color.ink : Color.black.opacity(0.1))
                                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                                .overlay {
                                    if checked {
                                        Image("icon-check").resizable().frame(width: 15, height: 15)
                                            .foregroundStyle(.white)
                                    }
                                }
                                .frame(width: 25, height: 25).padding(7)
                        }
                }
                .accessibilityLabel("Sample \(id)")
                .disabled(!checked && selected.count >= capacity)
                .accessibilityIdentifier("import.sample.\(id)")
                .accessibilityAddTraits(checked ? .isSelected : [])
            }
        }
        .padding(.top, 18)
    }

    @ViewBuilder private var picker: some View {
        PageTitle(text: "choose samples.", face: selected.isEmpty ? "curious" : "happy")
        Text("Sample items available to import.")
            .font(.dm(15)).foregroundStyle(Color.secondaryInk)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
        grid(available)
        caption("Originals stay where they are.")
        Spacer(minLength: 16)
        Button("Review \(count)") {
            reviewing = selected
            step = .review
        }
        .buttonStyle(VaultActionStyle())
        .accessibilityIdentifier("import.review")
        .disabled(selected.isEmpty)
    }

    @ViewBuilder private var review: some View {
        PageTitle(text: "review import.", face: "focused")
        Text("\(count) from \(source.rawValue)")
            .font(.dm(15)).foregroundStyle(Color.secondaryInk)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
        if source == .practice {
            grid(reviewing)
        } else {
            ReviewList(count: media.count) {
                if let tree {
                    DisclosureGroup("\(tree.paths.count) folders including the root") {
                        ForEach(tree.paths, id: \.self) { path in
                            Text(path).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(15).background(.white)
                }
                ForEach(media.indices, id: \.self) { [media, tree] index in
                    let item = media[index]
                    let row = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                        : AnyLayout(HStackLayout())
                    row {
                        VStack(alignment: .leading) {
                            if let tree { Text(tree.parents[index]).font(.dm(13)).foregroundStyle(Color.secondaryInk) }
                            let labels = item.reviewLabels(index: index, hideFilenames: library.hideFilenames)
                            Text(labels.title).multilineTextAlignment(.leading)
                            if let motion = labels.motion {
                                Label(motion, systemImage: "livephoto").font(.dm(13))
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                        Text(Int64(item.length + (item.motion?.length ?? 0)), format: .byteCount(style: .file))
                            .font(.dm(13)).foregroundStyle(Color.secondaryInk)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(15)
                    .background(.white, in: RoundedRectangle(cornerRadius: 7))
                    .accessibilityElement(children: .combine)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .padding(.top, 16)
        }
        VStack(spacing: 2) {
            Menu {
                Button("This vault") { destination = nil }
                ForEach(folders, id: \.self) { name in
                    Button(name) { destination = name }
                }
            } label: {
                row("Save in folder", icon: "folder", value: destination ?? "This vault")
            }
            .accessibilityIdentifier("import.destination")
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .padding(.top, 16)
        if source == .practice {
            caption("Only new samples are imported. Existing copies stay in place.")
        } else {
            switch source {
            case .photos:
                caption("Originals stay in Photos. A Live Photo keeps the image and video together, including any sound.")
            case .camera:
                caption("Only Vault will keep this capture. Canceling or leaving Vault before import discards it.")
            case .folder:
                if let folderRoot {
                    caption("Save as \(folderRoot). Includes hidden files. Finder metadata is skipped. Originals stay in Files.")
                } else {
                    caption("The path is too long. Choose a different destination.")
                }
            default:
                caption("Vault saves a copy of each file. Your originals stay in Files.")
            }
        }
        Spacer(minLength: 16)
        Button(source == .practice ? "Import sample items" : source == .folder ? "Import folder" : "Import \(count)", action: save)
            .buttonStyle(VaultActionStyle())
            .accessibilityIdentifier("import.commit")
            .disabled(source == .practice ? selected.isEmpty : source == .folder ? folderRoot == nil : media.isEmpty)
        if source == .practice {
            Button("Preview an interruption") { step = .paused }
                .buttonStyle(VaultTextActionStyle())
                .accessibilityIdentifier("import.pause")
                .disabled(selected.isEmpty)
        } else {
            Button("Cancel import", action: cancel)
                .buttonStyle(VaultTextActionStyle())
                .accessibilityIdentifier("import.cancel")
        }
    }

    private func result(_ scene: String, title: String, detail: String) -> some View {
        VStack(spacing: 16) {
            Illustration(name: scene)
                .keyframeAnimator(initialValue: CGFloat.zero, repeating: false) { [reduceMotion] view, height in
                    view.offset(y: reduceMotion || scene != "saved" ? 0 : height)
                } keyframes: { _ in
                    CubicKeyframe(-12, duration: 0.22)
                    CubicKeyframe(0, duration: 0.33)
                }
            heading(title)
            Text(detail).font(.dm(15)).foregroundStyle(Color.secondaryInk)
                .multilineTextAlignment(.center)
        }
        .frame(maxHeight: .infinity)
        .padding(.vertical, 16)
    }

    @ViewBuilder private var paused: some View {
        result("import-paused", title: "import paused.",
               detail: "No files have been saved yet.\nYour originals are still in place.")
        Button("Retry import", action: save)
            .buttonStyle(VaultActionStyle())
            .accessibilityIdentifier("import.retry")
        Button("Review items") { step = .review }
            .buttonStyle(VaultTextActionStyle())
            .accessibilityIdentifier("import.resumeReview")
    }

    @ViewBuilder private func complete(_ total: Int) -> some View {
        let items = total == 1 ? "1 item" : "\(total) items"
        let detail = switch source {
        case .folder: "Saved \(destination ?? "folder") with \(items). Your originals are unchanged."
        case .camera: "Saved to \(destination ?? "this vault"). No copy was added to Photos."
        default: "\(items) saved to \(destination ?? "This vault").\nYour originals are unchanged."
        }
        result("saved", title: source == .folder ? "folder added." : "files added.", detail: detail)
        Button(source == .folder ? "View folders" : "View files", action: close)
            .buttonStyle(VaultActionStyle())
            .accessibilityIdentifier("import.viewFiles")
        Button("Add more") { step = .add }
            .buttonStyle(VaultTextActionStyle())
            .accessibilityIdentifier("import.addMore")
    }
}
