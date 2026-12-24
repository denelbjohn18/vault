import SwiftUI
import UniformTypeIdentifiers

struct SampleImportView: View {
    let existing: [Int]
    let folders: [String]
    let commit: ([Int], String?) async throws -> Void
    let importMedia: ([MediaSource], String?) async throws -> Void
    let close: () -> Void

    private enum Step: Hashable {
        case add, choose, review, paused, saved(Int)
    }

    private enum Source: String {
        case photos = "Photos", files = "Files", practice = "Bundled samples"
    }

    private let samples = [10, 11, 12, 1, 5, 2, 3, 4, 6, 7, 8, 9]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Step = .add
    @State private var source: Source = .practice
    @State private var pickingPhotos = false
    @State private var pickingFiles = false
    @State private var request: Source?
    @State private var media: [MediaSource] = []
    @State private var selected: [Int] = []
    @State private var reviewing: [Int] = []
    @State private var destination: String?
    @State private var task: Task<Void, Never>?
    @State private var failure: String?
    @State private var added = Set<Int>()

    private var available: [Int] {
        samples.filter { !existing.contains($0) && !added.contains($0) }
    }

    private var capacity: Int {
        max(0, LibraryCatalog.itemLimit - Set(existing).union(added).count)
    }

    private var count: String {
        let total = source == .practice ? selected.count : media.count
        return total == 1 ? "1 item" : "\(total) items"
    }

    private func cancel() {
        request = nil
        task?.cancel()
        media = []
        selected = []
        reviewing = []
        destination = nil
        step = .add
    }

    private func prepare(_ selection: MediaSelection, from origin: Source) {
        guard request == origin, task == nil else { return }
        request = nil
        task = Task {
            defer { task = nil }
            do {
                let sources = try await selection.prepare(limit: capacity)
                try Task.checkCancellation()
                guard !sources.isEmpty else { return }
                media = sources
                source = origin
                destination = nil
                step = .review
            } catch {
                guard !Task.isCancelled else { return }
                if case StoreError.tooLarge = error {
                    let size = StreamResource.maxLength >> 30
                    failure = "Choose up to \(capacity) items. Each file must be \(size) GiB or smaller."
                } else {
                    failure = "Choose downloaded photos, videos or individual files. Check available space and try again. Nothing was added."
                }
            }
        }
    }

    private func save() {
        guard task == nil, step == .review || step == .paused else { return }
        var remaining = Set(available)
        let batch = selected.filter { remaining.remove($0) != nil }
        let total = source == .practice ? batch.count : media.count
        guard total > 0 else { return }
        task = Task {
            defer { task = nil }
            do {
                try Task.checkCancellation()
                if source == .practice {
                    try await commit(batch, destination)
                    added.formUnion(batch)
                } else {
                    try await importMedia(media, destination)
                    media = []
                }
                step = .saved(total)
            } catch {
                if Task.isCancelled { cancel() }
                else { failure = "Check free space and retry, or go back to cancel. Your originals are unchanged." }
            }
        }
    }

    var body: some View {
        VaultPage {
            switch step {
            case .add: sources
            case .choose: picker
            case .review: review
            case .paused: paused
            case .saved(let total): complete(total)
            }
        }
        .id(step)
        .disabled(task != nil)
        .overlay {
            if task != nil {
                VStack(spacing: 12) {
                    ProgressView(step == .add ? "Preparing files for review…" : "Saving and verifying files…")
                    Button("Cancel import") { task?.cancel() }.frame(minHeight: 44)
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
        .fileImporter(isPresented: $pickingFiles, allowedContentTypes: [.data],
                      allowsMultipleSelection: true) { result in
            guard request == .files else { return }
            switch result {
            case .success(let urls): prepare(.files(urls), from: .files)
            case .failure:
                request = nil
                failure = "Files couldn’t open this selection. Try downloaded files on this device."
            }
        } onCancellation: { request = nil }
        .onDisappear(perform: cancel)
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

    private func bar(back: (() -> Void)? = nil) -> some View {
        HStack {
            if let back {
                RoundButton(name: "Back", icon: "caret-left", action: back)
                    .accessibilityIdentifier("import.back")
                Spacer()
            } else {
                Spacer()
                RoundButton(name: "Close", icon: "x", action: close)
                    .accessibilityIdentifier("import.close")
            }
        }
        .frame(height: 50)
        .padding(.bottom, 14)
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
        bar()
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
        if capacity == 0 {
            caption("This vault has reached its limit of \(LibraryCatalog.itemLimit) items.")
        } else {
            caption("Test with replaceable copies. Choose downloaded items to stay offline. Photos and Files may download cloud items. Live Photos import as stills. Originals stay in place.")
        }

        Text("Practice import").font(.dm(17, .bold)).padding(.vertical, 18)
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
        HStack(spacing: 8) {
            VStack {
                Image("scene-camera").resizable().scaledToFit().frame(height: 116)
                    .accessibilityHidden(true)
                Text("Private camera")
                Text("Unavailable").font(.dm(13))
            }
            .frame(maxWidth: .infinity, minHeight: 217)
            .background(.white, in: RoundedRectangle(cornerRadius: 30))

            VStack(spacing: 12) {
                Image("icon-feather").resizable().frame(width: 42, height: 42)
                    .padding(7).background(Color(red: 0.64, green: 0.54, blue: 0.87), in: Circle())
                    .accessibilityHidden(true)
                Text("Write a note")
                Text("Unavailable").font(.dm(13))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 217)
            .background(Color.ink, in: RoundedRectangle(cornerRadius: 30))
        }
        .font(.dm(17, .semibold))

        Spacer(minLength: 0)
    }

    private func row(_ title: String, icon: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image("icon-\(icon)").resizable().frame(width: 23, height: 23).accessibilityHidden(true)
            Text(title)
            Spacer()
            Text(value).font(.dm(13)).foregroundStyle(Color.secondaryInk)
            Image("icon-caret-right").resizable().frame(width: 16, height: 16).accessibilityHidden(true)
        }
        .padding(.horizontal, 15)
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
        bar { step = .add }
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
        bar {
            if source == .practice { step = .choose }
            else { cancel() }
        }
        PageTitle(text: "review import.", face: "focused")
        Text("\(count) from \(source.rawValue)")
            .font(.dm(15)).foregroundStyle(Color.secondaryInk)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
        if source == .practice {
            grid(reviewing)
        } else {
            VStack(spacing: 2) {
                ForEach(Array(media.enumerated()), id: \.offset) { _, item in
                    HStack {
                        Text(item.name).multilineTextAlignment(.leading)
                        Spacer()
                        Text(Int64(item.length), format: .byteCount(style: .file))
                            .font(.dm(13)).foregroundStyle(Color.secondaryInk)
                    }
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
            if source == .practice {
                Toggle("Skip duplicates", isOn: .constant(true))
                    .tint(Color.switchOn)
                    .disabled(true)
                    .padding(.horizontal, 15).frame(minHeight: 62)
                    .background(.white, in: RoundedRectangle(cornerRadius: 7))
                Toggle("Optimize storage", isOn: .constant(false))
                    .disabled(true)
                    .padding(.horizontal, 15).frame(minHeight: 62)
                    .background(.white, in: RoundedRectangle(cornerRadius: 7))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .padding(.top, 16)
        if source == .practice {
            caption("Duplicates are always skipped. Storage optimization is unavailable for samples.")
        } else {
            caption(source == .photos
                    ? "Vault saves the current version from Photos. Live Photos become still images. Originals stay in Photos."
                    : "Vault saves a copy of each file. Your originals stay in Files.")
        }
        Spacer(minLength: 16)
        Button(source == .practice ? "Import sample items" : "Import \(count)", action: save)
            .buttonStyle(VaultActionStyle())
            .accessibilityIdentifier("import.commit")
            .disabled(source == .practice ? selected.isEmpty : media.isEmpty)
        if source == .practice {
            Button("Preview an interruption") { step = .paused }
                .font(.dm(14, .medium)).frame(minHeight: 44)
                .accessibilityIdentifier("import.pause")
                .disabled(selected.isEmpty)
        } else {
            Button("Cancel import", action: cancel)
                .font(.dm(14, .medium)).frame(minHeight: 44)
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
        bar { step = .review }
        result("import-paused", title: "import paused.",
               detail: "No files have been saved yet.\nYour originals are still in place.")
        Button("Retry import", action: save)
            .buttonStyle(VaultActionStyle())
            .accessibilityIdentifier("import.retry")
        Button("Review items") { step = .review }
            .font(.dm(14, .medium)).frame(minHeight: 44)
            .accessibilityIdentifier("import.resumeReview")
    }

    @ViewBuilder private func complete(_ total: Int) -> some View {
        bar()
        let items = total == 1 ? "1 item" : "\(total) items"
        result("saved", title: "files added.",
               detail: "\(items) saved to \(destination ?? "This vault").\nYour originals are unchanged.")
        Button("View files", action: close)
            .buttonStyle(VaultActionStyle())
            .accessibilityIdentifier("import.viewFiles")
        Button("Add more") { step = .add }
            .font(.dm(14, .medium)).frame(minHeight: 44)
            .accessibilityIdentifier("import.addMore")
    }
}
