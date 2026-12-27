import SwiftUI

struct LibraryView: View {
    let tab: LibraryTab
    let library: SampleLibrary
    private var samples: [Int] { library.samples }
    private var folders: [String: [Int]] { library.folders }
    let lock: () -> Void
    let add: () -> Void

    private enum Page: Hashable, Identifiable {
        case folder(String), search, select([Int]), move, viewer([Int], Int), export([Int]), trash
        var id: Self { self }
        var isViewer: Bool {
            if case .viewer = self { return true }
            return false
        }
    }

    @State private var cover: Page?
    @State private var path: [Page] = []
    @State private var filter = "All"
    @State private var query = ""
    @State private var selection: Set<Int> = []
    @State private var creatingFolder = false
    @State private var folderName = ""
    @Namespace private var photoTransition
    @State private var currentPhoto: PhotoGridLocation?
    @State private var viewerIndex = 0
    @State private var scrollToPhoto: PhotoGridLocation?
    @State private var photoGridRegistry = PhotoGridScrollRegistry()
    @State private var viewerIsZoomed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSize

    private var usesPhotoZoom: Bool {
        if #available(iOS 18, *) { return !reduceMotion }
        return false
    }

    var body: some View {
        Group {
            if tab == .folders {
                folderList(moving: false)
            } else {
                files()
            }
        }
        .onChange(of: samples.count) { previous, current in
            if current > previous { filter = "All" }
        }
        .onChange(of: tab) { _, _ in
            filter = "All"
            creatingFolder = false
            folderName = ""
        }
        .accessibilityHidden(cover != nil)
        // Register these dependencies before presentation so its initial zoom source is never stale.
        .fullScreenCover(item: $cover, onDismiss: clearPresentation) { [currentPhoto, viewerIsZoomed, usesPhotoZoom] first in
            NavigationStack(path: $path) {
                destination(first, presented: true)
                    .navigationDestination(for: Page.self) { destination($0) }
            }
            .disabled(library.saving)
            .interactiveDismissDisabled(viewerIsZoomed)
            .modifier(PhotoZoomTransition(source: currentPhoto, namespace: photoTransition,
                                          enabled: usesPhotoZoom && first.isViewer))
        }
    }

    private func clearPresentation() {
        path = []
        selection = []
        query = ""
        creatingFolder = false
        folderName = ""
        viewerIsZoomed = false
        scrollToPhoto = nil
    }

    private func contents(of title: String) -> [Int] {
        let members = Set(folders[title] ?? [])
        return samples.filter(members.contains)
    }

    private func open(_ page: Page) {
        if cover == nil { cover = page } else { path.append(page) }
    }

    private func back() {
        if path.isEmpty { cover = nil } else { path.removeLast() }
    }

    private func destination(_ page: Page, presented: Bool = false) -> some View {
        Group {
            switch page {
            case .folder(let name): files(in: name)
            case .search: search
            case .trash: TrashView(library: library, close: back, lock: lock)
            case .select(let ids): select(ids)
            case .move: folderList(moving: true)
            case .export(let ids):
                ExportReview(ids: ids, library: library, lock: lock, close: back)
            case .viewer(let ids, _):
                ItemViewer(ids: ids, library: library, index: $viewerIndex, nativeZoom: usesPhotoZoom, lock: lock,
                           itemChanged: { id in
                               if let current = currentPhoto, current.item != id {
                                   let location = PhotoGridLocation(origin: current.origin, item: id)
                                   currentPhoto = location
                                   scrollToPhoto = location
                                   photoGridRegistry.reveal(location)
                               }
                           }, zoomChanged: { viewerIsZoomed = $0 },
                           back: { viewerIsZoomed = false; back() },
                           removed: { viewerIsZoomed = false; cover = nil }, export: { open(.export([$0])) })
                    .interactiveDismissDisabled(viewerIsZoomed)
                    .modifier(PhotoZoomTransition(source: currentPhoto, namespace: photoTransition,
                                                  enabled: usesPhotoZoom && !presented))
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func files(in folder: String? = nil) -> some View {
        let source = folder.map { contents(of: $0) } ?? samples
        let favorites = library.favorites
        let visible = source.filter { id in
            switch filter {
            case "Photos": library.media[id]?.isImage ?? (id != 3)
            case "Videos": library.media[id]?.isVideo ?? (id == 3)
            case "Audio": library.media[id]?.isAudio == true
            case "Other": library.media[id].map { !$0.isImage && !$0.isVideo && !$0.isAudio } ?? false
            case "Favorites": favorites.contains(id)
            case "Unavailable": library.hasUnavailablePart(id)
            default: true
            }
        }
        let children = folder.map { library.catalog.children(of: $0) } ?? []
        let origin: PhotoGridOrigin = folder.map(PhotoGridOrigin.folder) ?? .library
        let categories = ["All", "Photos", "Videos", "Favorites", "Other", "Audio"] +
            (library.unavailable.isEmpty ? [] : ["Unavailable"])
        return VStack(spacing: 0) {
            VaultToolbar {
                if folder != nil {
                    RoundButton(name: "Back", icon: "caret-left", action: back)
                } else {
                    Button { open(.trash) } label: {
                        Image(systemName: "trash").font(.system(size: 19))
                            .frame(width: 44, height: 44).background(.white, in: Circle())
                    }
                    .accessibilityLabel("Trash")
                    .accessibilityValue(library.trash.count == 1 ? "1 item" : "\(library.trash.count) items")
                }
                if verticalSize == .compact {
                    Text(folder ?? "your files.").font(.dm(18, .bold)).lineLimit(1)
                        .truncationMode(.middle).accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 0)
                chip("Select", size: 15) {
                    selection = []
                    open(.select(visible))
                }
                .disabled(visible.isEmpty)
                .opacity(visible.isEmpty ? 0.35 : 1)
                RoundButton(name: "Search", icon: "magnifying-glass") {
                    query = ""
                    open(.search)
                }
                lockButton
            }
            PhotoGridScroll(origin: origin, returningTo: scrollToPhoto, bottomInset: folder == nil ? 90 : 0,
                            registry: photoGridRegistry) {
                libraryPage(bottom: folder == nil ? 124 : 40) {
                    if verticalSize != .compact {
                        let count = visible.count == 1 ? "1 item" : "\(visible.count) items"
                        heading(folder ?? "your files.", subtitle: "\(count) · Only in this vault.")
                    }
                    chips(categories, active: filter) { filter = $0 }.padding(.bottom, 14)
                    if !children.isEmpty {
                        folderGrid(children, moving: false, parent: folder).padding(.bottom, 12)
                    }
                    grid(visible, scope: visible, origin: origin)
                    if visible.isEmpty && children.isEmpty {
                        VStack(spacing: 12) {
                            Illustration(name: "file-search")
                            if filter != "All" {
                                Text("No matching files.")
                                Button("Show all files") { filter = "All" }
                                    .buttonStyle(VaultActionStyle(narrow: true, light: true))
                            } else if folder != nil {
                                Text("No files yet. Select items in Files and choose Move to folder.")
                            } else {
                                Button("Add files", action: add).buttonStyle(VaultActionStyle(narrow: true))
                            }
                        }
                        .font(.dm(14)).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .background(Color.appCanvas.ignoresSafeArea())
    }

    private var lockButton: some View {
        RoundButton(name: "Lock now", icon: "lock-simple", action: lock)
    }

    private var search: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = library.isUnlocked ? library.catalog.searchResults(for: term) : []
        return VStack(spacing: 0) {
            VaultToolbar {
                RoundButton(name: "Back", icon: "caret-left", action: back)
                Spacer()
                lockButton
            }
            PhotoGridScroll(origin: .search, returningTo: scrollToPhoto, registry: photoGridRegistry) {
                libraryPage {
                    heading("search.", face: term.isEmpty ? "searching" : results.isEmpty ? "focused" : "happy")
                    HStack(spacing: 10) {
                        icon("magnifying-glass")
                        TextField("Search this vault", text: $query)
                            .autocorrectionDisabled().submitLabel(.search)
                        if !query.isEmpty {
                            Button { query = "" } label: { icon("x", 18).frame(width: 44, height: 44) }
                                .accessibilityLabel("Clear search")
                        }
                    }
                    .padding(.horizontal, 16).frame(minHeight: 52).background(.white, in: Capsule())
                    chips(library.media.isEmpty ? ["Coast", "Blue", "Town", "Lemon"] : ["Photo", "Video", "Audio", "Document", "File"]) { query = $0 }
                        .padding(.top, 16).padding(.bottom, 27)
                    if results.isEmpty {
                        VStack(spacing: 15) {
                            Text("No matches").font(.dm(17, .semibold))
                            Text("Try another word or tap a suggestion above.")
                                .font(.dm(13)).foregroundStyle(Color.secondaryInk)
                        }
                        .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                    } else {
                        grid(results, scope: results, origin: .search)
                    }
                }
            }
        }
        .background(Color.appCanvas.ignoresSafeArea())
    }

    private func grid(_ ids: [Int], scope: [Int], selecting: Bool = false, origin: PhotoGridOrigin = .library) -> some View {
        let favorites = library.favorites
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: PhotoGridLayout.gap), count: PhotoGridLayout.columns),
                         spacing: PhotoGridLayout.gap) {
            ForEach(ids, id: \.self) { id in
                let selected = selection.contains(id)
                Button {
                    if selecting {
                        if selected { selection.remove(id) } else { selection.insert(id) }
                    } else if let index = scope.firstIndex(of: id) {
                        viewerIndex = index
                        currentPhoto = PhotoGridLocation(origin: origin, item: id)
                        scrollToPhoto = nil
                        viewerIsZoomed = false
                        open(.viewer(scope, index))
                    }
                } label: {
                    MediaPreview(library: library, id: id)
                        .clipShape(.rect(cornerRadius: 10))
                        .overlay(alignment: selecting ? .topTrailing : .bottomTrailing) {
                            Group {
                                if selecting {
                                    Circle().fill(selected ? Color.ink : .black.opacity(0.07))
                                        .overlay { if selected { icon("check", 17) } }
                                        .overlay { Circle().strokeBorder(.white, lineWidth: 2) }
                                        .frame(width: 25, height: 25)
                                } else if library.hasUnavailablePart(id) {
                                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                                } else if id == 3 {
                                    Text("0:24").font(.dm(10)).padding(4)
                                        .background(.black.opacity(0.55), in: .rect(cornerRadius: 5))
                                } else if favorites.contains(id) {
                                    icon("heart-fill", 15)
                                }
                            }
                            .foregroundStyle(.white).shadow(color: .black.opacity(0.3), radius: 4).padding(7)
                        }
                }
                .accessibilityLabel(library.displayName(id))
                .accessibilityIdentifier("\(origin.accessibilityPrefix).item.\(id)")
                .accessibilityValue([library.media[id]?.kind ?? (id == 3 ? "Video poster" : "Photo"),
                                     favorites.contains(id) ? "Favorite" : nil,
                                     library.hasUnavailablePart(id) ? "Original unavailable" : nil].compactMap { $0 }.joined(separator: ", "))
                .accessibilityAddTraits(selecting && selected ? .isSelected : [])
                .id(PhotoGridLocation(origin: origin, item: id))
                .modifier(PhotoZoomSource(location: PhotoGridLocation(origin: origin, item: id),
                                          namespace: photoTransition, enabled: !selecting && usesPhotoZoom))
            }
        }
        .background {
            if !selecting { PhotoGridScrollProbe(origin: origin, ids: ids, registry: photoGridRegistry) }
        }
    }

    private func select(_ ids: [Int]) -> some View {
        let all = selection.count == ids.count
        return VStack(spacing: 0) {
            VaultToolbar {
                RoundButton(name: "Back", icon: "caret-left", action: back)
                Spacer(minLength: 0)
                MoveToTrashButton(library: library, items: selection) { cover = nil }
                    .frame(maxWidth: 76)
                chip(all ? "Clear" : "Select all", size: 15) { selection = all ? [] : Set(ids) }
                lockButton
            }
            libraryPage(bottom: 20) {
                heading("\(selection.count) selected.", face: selection.isEmpty ? "curious" : "happy")
                grid(ids, scope: ids, selecting: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { selectionActions(ids) }
                VStack(spacing: 6) { selectionActions(ids) }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .frame(maxWidth: 560)
            .disabled(selection.isEmpty)
        }
        .background(Color.appCanvas.ignoresSafeArea())
    }

    @ViewBuilder private func selectionActions(_ ids: [Int]) -> some View {
        Button("Share selection") { open(.export(ids.filter(selection.contains))) }
            .buttonStyle(VaultActionStyle())
            .accessibilityIdentifier("export.selection")
            .accessibilityHint("Review originals before exporting to Files")
        Button("Move to folder") { open(.move) }
            .buttonStyle(VaultActionStyle(light: true))
    }

    private func folderList(moving: Bool) -> some View {
        let name = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let duplicate = folders.keys.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
        let full = folders.count >= LibraryCatalog.folderLimit
        let tooLong = name.utf8.count > LibraryCatalog.folderNameLimit
        let disabled = name.isEmpty || duplicate || full || tooLong
        return VStack(spacing: 0) {
            VaultToolbar {
                if moving { RoundButton(name: "Back", icon: "caret-left", action: back) }
                Spacer()
                RoundButton(name: "New folder", icon: "folder-plus") {
                    folderName = ""
                    creatingFolder.toggle()
                }
                lockButton
            }
            libraryPage(bottom: moving ? 40 : 126) {
                heading(moving ? "move to." : "folders.", subtitle: "Folders in this vault.", face: "curious")
                if creatingFolder {
                    HStack {
                        TextField("Folder name", text: $folderName)
                            .padding(.horizontal, 16).frame(minHeight: 52).background(.white, in: Capsule())
                        Button {
                            Task {
                                if await library.change({ $0.folders[name] = [] }) {
                                    creatingFolder = false
                                    folderName = ""
                                }
                            }
                        } label: {
                            icon("check").foregroundStyle(.white)
                                .frame(width: 44, height: 44).background(Color.ink, in: Circle())
                        }
                        .accessibilityLabel("Create folder").disabled(disabled)
                        .opacity(disabled ? 0.35 : 1)
                    }
                    .padding(.bottom, 16)
                    if full || tooLong || duplicate {
                        Text(full ? "This vault has reached its folder limit." : tooLong ? "Choose a shorter name." : "Choose a new folder name.").font(.dm(13)).padding(.bottom, 8)
                    }
                } else if folders.isEmpty {
                    Text("Tap the folder button above to create your first folder.")
                        .font(.dm(14)).foregroundStyle(Color.secondaryInk)
                }
                folderGrid(moving ? folders.keys.sorted() : library.catalog.children(of: nil), moving: moving)
            }
        }
        .background(Color.appCanvas.ignoresSafeArea())
    }

    private func folderGrid(_ names: [String], moving: Bool, parent: String? = nil) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 11) {
            ForEach(names, id: \.self) { title in
                let files = contents(of: title)
                let count = library.catalog.children(of: title).count
                let label = parent.map { String(decoding: title.utf8.dropFirst($0.utf8.count + 1), as: UTF8.self) } ?? title
                Button {
                    if moving {
                        var updated = folders.mapValues { $0.filter { !selection.contains($0) } }
                        updated[title, default: []] += samples.filter(selection.contains)
                        assert(selection.isSubset(of: Set(updated[title] ?? [])))
                        Task {
                            if await library.change({ $0.folders = updated }) { cover = nil }
                        }
                    } else {
                        filter = "All"
                        open(.folder(title))
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.aspectRatio(1.34, contentMode: .fit).overlay {
                            if library.catalog.hideCovers != true, let first = files.first {
                                MediaPreview(library: library, id: first, mode: .fill).id(first)
                            } else {
                                Image("scene-file-search").resizable().scaledToFit()
                            }
                        }.clipped().accessibilityHidden(true)
                        Text(label).font(.dm(15, .semibold)).lineLimit(2)
                            .padding(.horizontal, 13).padding(.top, 8)
                        Text((files.count == 1 ? "1 item" : "\(files.count) items") +
                             (count == 0 ? "" : count == 1 ? " · 1 folder" : " · \(count) folders"))
                            .font(.dm(12)).foregroundStyle(Color.secondaryInk)
                            .padding(.horizontal, 13).padding(.top, 2).padding(.bottom, 13)
                    }
                    .background(.white).clipShape(.rect(cornerRadius: 19))
                }
            }
        }
    }
}

@MainActor
private func libraryPage<Content: View>(bottom: CGFloat = 40, @ViewBuilder content: @escaping () -> Content) -> some View {
    VaultPage(bottom: bottom, content: content)
        .foregroundStyle(Color.ink).font(.dm(15)).buttonStyle(.plain)
}

@MainActor
private func heading(_ title: String, subtitle: String? = nil, face: String? = nil) -> some View {
    VStack(alignment: .leading, spacing: 8) {
        PageTitle(text: title, face: face).padding(.trailing, 6)
        if let subtitle { Text(subtitle).foregroundStyle(Color.secondaryInk).frame(minHeight: 22) }
    }
    .padding(.leading, 1).padding(.bottom, 18)
}

@MainActor
private func icon(_ name: String, _ size: CGFloat = 22) -> some View {
    Image("icon-\(name)").resizable().scaledToFit().frame(width: size, height: size)
}

@MainActor
private func chips(_ names: [String], active: String? = nil, action: @escaping (String) -> Void) -> some View {
    ScrollView(.horizontal) {
        HStack(spacing: 7) {
            ForEach(names, id: \.self) { name in
                chip(name, selected: name == active) { action(name) }
            }
        }
    }.scrollIndicators(.hidden)
}

@MainActor
private func chip(_ title: String, size: CGFloat = 13, selected: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(title).font(.dm(size, .medium)).foregroundStyle(selected ? Color.white : .ink)
            .padding(.horizontal, 15).frame(minHeight: 44)
            .background(selected ? Color.ink : .white, in: Capsule())
    }
    .accessibilityAddTraits(selected ? .isSelected : [])
}

extension SampleLibrary {
    func displayName(_ id: Int) -> String {
        hideFilenames ? "Private item" : media[id]?.name ?? fixture(id).name
    }

    func displaySize(_ id: Int) -> String {
        guard let length = lengths[id] else { return "Unavailable" }
        let motion = media[id]?.motionID.flatMap { lengths[$0] } ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(length + motion), countStyle: .file)
    }

    func trashDetail(_ id: Int) -> String {
        guard hasUnavailablePart(id) else { return displaySize(id) }
        guard let part = intactLivePhotoPart(of: id) else { return "Original unavailable" }
        let remaining = part == id ? "Still image remains." : "Motion video remains."
        return "\(remaining) Restore, then choose Share to save it."
    }

    func permanentDeletionMessage(for items: Set<Int>) -> String {
        let size = ByteCountFormatter.string(fromByteCount: Int64(size(of: items)), countStyle: .file)
        let partial = items.contains { intactLivePhotoPart(of: $0) != nil }
        let warning = partial ? "This also deletes the remaining parts of damaged Live Photos. To keep them, cancel, restore the items and choose Share. " : ""
        return "\(warning)This removes \(size) from this vault, including any Live Photo motion. This can’t be undone. Existing backups, exports and source files are unchanged."
    }
}

private struct ItemViewer: View {
    let ids: [Int]
    let library: SampleLibrary
    @Binding var index: Int
    let nativeZoom: Bool
    let lock: () -> Void
    let itemChanged: (Int) -> Void
    let zoomChanged: (Bool) -> Void
    let back: () -> Void
    let removed: () -> Void
    let export: (Int) -> Void

    @State private var showingInfo = false
    @State private var showingEditor = false
    @State private var photoDetails: PhotoDetails?
    @State private var toast = ""
    @State private var immersive = false
    @State private var pagingProgress = PhotoPagingProgress()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSize

    private var item: Int { ids[index] }
    private var saved: Bool { library.favorites.contains(item) }
    private var kind: String {
        library.media[item]?.kind ?? (item == 3 ? "Synthetic video poster" : "Synthetic photo")
    }
    private var canEdit: Bool {
        !library.hasUnavailablePart(item) && item != 3 &&
        (library.media[item].map { $0.isImage && $0.motionID == nil } ?? true)
    }
    private func name(_ id: Int) -> String { library.displayName(id) }

    var body: some View {
        ZStack {
            Color.appCanvas.ignoresSafeArea()
            VStack(spacing: 0) {
                if !immersive { header.transition(.opacity) }
                PhotoPager(library: library, ids: ids, index: $index, progress: pagingProgress, immersive: immersive,
                           toggleControls: { toast = ""; immersive.toggle() },
                           dismissPhoto: nativeZoom ? nil : back, zoomChanged: zoomChanged)
                if !immersive { footer.transition(.opacity) }
            }
            .ignoresSafeArea(edges: immersive ? .all : [])
        }
        .statusBarHidden(immersive)
        .foregroundStyle(Color.ink)
        .tint(Color.ink)
        .persistentSystemOverlays(immersive ? .hidden : .automatic)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: immersive)
        .onChange(of: index, initial: true) { _, _ in
            itemChanged(item)
            toast = ""
            photoDetails = nil
            if library.media[item]?.isImage == false || library.hasUnavailablePart(item) { immersive = false }
        }
        .task(id: item) {
            photoDetails = nil
            let requested = item
            let details = await PhotoDetails.load(library: library, id: requested)
            guard !Task.isCancelled, library.isUnlocked, requested == item else { return }
            photoDetails = details
        }
        .onChange(of: library.lengths[item]) { _, length in
            if length == nil {
                photoDetails = nil
                showingInfo = false
                showingEditor = false
            }
        }
        .onDisappear { photoDetails = nil }
        .accessibilityAction(.escape) { back() }
        .sheet(isPresented: $showingInfo) { information }
        .sheet(isPresented: $showingEditor) {
            PhotoEditor(library: library, id: item) { toast = "Edited copy saved" }
        }
        .overlay(alignment: .bottom) {
            if !toast.isEmpty && !immersive {
                HStack(spacing: 10) {
                    if toast == "Added to Favorites" {
                        Image("toast-favorite").resizable().scaledToFit().frame(width: 28, height: 31)
                            .accessibilityHidden(true)
                    }
                    Text(toast).font(.dm(14, .medium)).foregroundStyle(.white)
                }
                    .padding(.horizontal, 18).padding(.vertical, 11)
                    .background(Color.ink, in: Capsule())
                    .padding(.bottom, verticalSize == .compact ? 90 : 156)
                    .allowsHitTesting(false)
                    .task(id: toast) {
                        AccessibilityNotification.Announcement(toast).post()
                        do { try await Task.sleep(for: .seconds(2.4)) } catch { return }
                        if !Task.isCancelled { toast = "" }
                    }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: toast)
    }

    private var header: some View {
        VaultToolbar {
            RoundButton(name: "Back", icon: "caret-left", action: back)
            VStack(spacing: 2) {
                Text(name(item)).font(.dm(17, .bold)).lineLimit(1)
                    .truncationMode(.middle).accessibilityAddTraits(.isHeader)
                HStack(spacing: 6) {
                    Text("\(index + 1) of \(ids.count)").monospacedDigit().layoutPriority(1)
                    if !library.hideFilenames, let date = photoDetails?.capturedAt {
                        ViewThatFits(in: .horizontal) {
                            Text("· \(date.formatted(date: .abbreviated, time: .shortened))")
                                .fixedSize(horizontal: true, vertical: false)
                            Color.clear.frame(width: 0, height: 0)
                        }
                    }
                }
                .font(.dm(13, .medium)).foregroundStyle(Color.secondaryInk).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            RoundButton(name: "Lock now", icon: "lock-simple", action: lock)
                .accessibilityIdentifier("viewer.lock")
        }
    }

    private var previous: some View {
        RoundButton(name: "Previous item", icon: "caret-left") {
            index = (index + ids.count - 1) % ids.count
        }
    }

    private var next: some View {
        RoundButton(name: "Next item", icon: "caret-right") {
            index = (index + 1) % ids.count
        }
    }

    private var filmstrip: some View {
        HStack(spacing: 8) {
            previous
            PhotoFilmstrip(library: library, ids: ids, index: $index, progress: pagingProgress,
                           reduceMotion: reduceMotion)
                .frame(maxWidth: .infinity).frame(height: 48)
            next
        }
    }

    private var footer: some View {
        VStack(spacing: 12) {
            if library.hasUnavailablePart(item) {
                Text(library.survivingPart(of: item) != nil ?
                     "Part of this Live Photo is unavailable. Choose Share to review the remaining file." :
                     "An original is missing or damaged. Keep earlier backups and recheck in Vault storage.")
                    .font(.dm(14)).multilineTextAlignment(.center)
            }
            if item == 3 {
                Text("Video poster · preview only").font(.dm(14, .medium))
            }
            if ids.count > 1 && verticalSize != .compact { filmstrip }
            HStack(spacing: 8) {
                if ids.count > 1 && verticalSize == .compact { previous }
                actionBar
                if ids.count > 1 && verticalSize == .compact { next }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8).padding(.bottom, 6)
        .frame(maxWidth: 560)
    }

    private var actionBar: some View {
        HStack(spacing: 0) {
            tool("square.and.arrow.up", "Share") { export(item) }
                .accessibilityIdentifier("export.viewer")
                .accessibilityHint("Review the original before exporting to Files")
            tool(saved ? "heart.fill" : "heart", saved ? "Saved" : "Favorite", action: toggleFavorite)
                .accessibilityHint(saved ? "Remove from Favorites" : "Add to Favorites")
            tool("info.circle", "Info") { showingInfo = true }
                .accessibilityLabel("Item details")
                .accessibilityIdentifier("viewer.info")
            if canEdit {
                tool("slider.horizontal.3", "Edit") { showingEditor = true }
                    .accessibilityIdentifier("viewer.edit")
            }
            MoveToTrashButton(library: library, items: [item], done: removed)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 6).padding(.vertical, 6)
        .background(.white, in: RoundedRectangle(cornerRadius: 30))
        .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
    }

    private func tool(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { ViewerActionLabel(symbol: symbol, title: title) }
            .accessibilityLabel(title)
    }

    private func toggleFavorite() {
        let id = item, removing = saved
        Task {
            let changed = await library.change { catalog in
                if removing { catalog.favorites.remove(id) }
                else { catalog.favorites.insert(id) }
            }
            if changed { toast = removing ? "Removed from Favorites" : "Added to Favorites" }
        }
    }

    private var information: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Name", value: name(item))
                    LabeledContent("Type", value: kind)
                    LabeledContent("Size", value: library.displaySize(item))
                    if let width = photoDetails?.pixelWidth, let height = photoDetails?.pixelHeight {
                        LabeledContent("Dimensions", value: "\(width) × \(height)")
                    }
                    if !library.hideFilenames {
                        if let date = photoDetails?.capturedAt {
                            LabeledContent("Captured", value: date.formatted(date: .abbreviated, time: .shortened))
                        }
                        if let camera = photoDetails?.camera {
                            LabeledContent("Camera", value: camera)
                        }
                    }
                    LabeledContent("Position", value: "\(index + 1) of \(ids.count)")
                    LabeledContent("Favorite", value: saved ? "Yes" : "No")
                }
                if library.hasUnavailablePart(item) {
                    Section { Text("An original is missing or damaged. Check an earlier backup.") }
                }
                Section {
                    Text("Sharing exports the original file. It may include location and other embedded details.")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.dm(15))
            .scrollContentBackground(.hidden)
            .background(Color.appCanvas)
            .navigationTitle(library.media[item]?.isImage != false && item != 3 ? "Photo information" : "Item information")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showingInfo = false }
                        .accessibilityIdentifier("viewer.info.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .foregroundStyle(Color.ink)
        .tint(Color.ink)
    }
}

private struct ViewerActionLabel: View {
    let symbol: String
    let title: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 20)).frame(height: 22)
            Text(title).font(.dm(12, .medium)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, minHeight: 51)
        .contentShape(Rectangle())
    }
}

private struct MoveToTrashButton: View {
    let library: SampleLibrary
    let items: Set<Int>
    let done: () -> Void
    @State private var confirming = false
    @State private var failed = false

    var body: some View {
        Button { confirming = true } label: {
            ViewerActionLabel(symbol: "trash", title: "Trash")
        }
        .disabled(items.isEmpty)
        .accessibilityLabel("Move to Trash")
        .accessibilityIdentifier("files.trash")
        .alert(items.count == 1 ? "Move this item to Trash?" : "Move \(items.count) items to Trash?",
               isPresented: $confirming) {
            Button("Move to Trash", role: .destructive) {
                Task {
                    do { try await library.moveToTrash(items); done() }
                    catch { failed = library.isUnlocked }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can restore these items from Trash in this vault. New backups exclude them. Originals in Photos and Files stay where they are.")
        }
        .alert("Couldn’t move items to Trash", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: { Text("Check free space and try again.") }
    }
}

private struct TrashView: View {
    let library: SampleLibrary
    let close: () -> Void
    let lock: () -> Void
    @State private var selection: Set<Int> = []
    @State private var confirming = false
    @State private var failed = false

    var body: some View {
        let items = library.catalog.samples.filter(library.trash.contains)
        let all = selection.count == items.count
        return VStack(spacing: 0) {
            VaultToolbar {
                RoundButton(name: "Back", icon: "caret-left", action: close)
                Spacer()
                if !items.isEmpty {
                    chip(all ? "Clear" : "Select all") { selection = all ? [] : Set(items) }
                }
                RoundButton(name: "Lock now", icon: "lock-simple", action: lock)
            }
            libraryPage {
                heading("trash.", subtitle: items.isEmpty ? "Trash is empty." :
                        "Items stay encrypted here until you restore or permanently delete them. They use vault space and are left out of new backups.")
                if items.isEmpty {
                    Illustration(name: "file-search")
                } else {
                    Text("\(items.count) in Trash · \(Int64(library.size(of: library.trash)), format: .byteCount(style: .file))")
                        .font(.dm(14)).foregroundStyle(Color.secondaryInk)
                    LazyVStack(spacing: 4) {
                        ForEach(items, id: \.self) { id in
                            let selected = selection.contains(id)
                            Button {
                                if selected { selection.remove(id) } else { selection.insert(id) }
                            } label: {
                                HStack(spacing: 12) {
                                    MediaPreview(library: library, id: id, compact: true)
                                        .frame(width: 54, height: 54).clipShape(.rect(cornerRadius: 8))
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(library.displayName(id)).lineLimit(2).truncationMode(.middle)
                                        Text(library.trashDetail(id))
                                            .font(.dm(13)).foregroundStyle(Color.secondaryInk)
                                    }
                                    Spacer()
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                }
                                .padding(12).background(.white, in: .rect(cornerRadius: 12))
                            }
                            .accessibilityIdentifier("trash.item.\(id)")
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }.padding(.top, 14)
                }
            }
        }
        .background(Color.appCanvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            if !items.isEmpty {
                HStack {
                    Button("Restore (\(selection.count))") { apply(permanent: false) }
                        .buttonStyle(VaultTextActionStyle(size: 16))
                        .accessibilityIdentifier("trash.restore")
                    Spacer()
                    Button("Delete forever", role: .destructive) { confirming = true }
                        .buttonStyle(VaultTextActionStyle(size: 16))
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("trash.purge")
                }
                .buttonStyle(.plain).font(.dm(16, .semibold))
                .disabled(selection.isEmpty || library.saving)
                .frame(maxWidth: 520, minHeight: 48).padding(.horizontal, 20).padding(.vertical, 8)
                .background(.regularMaterial)
            }
        }
        .alert("Permanently delete \(selection.count) selected?", isPresented: $confirming) {
            Button("Delete permanently", role: .destructive) { apply(permanent: true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(library.permanentDeletionMessage(for: selection))
        }
        .alert("Couldn’t update Trash", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: { Text("Check free space and try again.") }
    }

    private func apply(permanent: Bool) {
        let chosen = selection
        Task {
            do {
                if permanent { try await library.deletePermanently(chosen) }
                else { try await library.restore(chosen) }
                selection = []
                if library.trash.isEmpty { close() }
            } catch { failed = library.isUnlocked }
        }
    }
}

extension LibraryCatalog {
    func searchResults(for term: String) -> [Int] {
        let items = activeItems
        guard !term.isEmpty else { return items }

        // Only the type and Live Photo status affect the label. Keep matches local to this query.
        struct Kind: Hashable {
            let identifier: String
            let live: Bool
        }
        var matches: [Kind: Bool] = [:]
        return items.filter { id in
            guard let file = media?[id] else {
                let sample = fixture(id)
                return sample.keywords.localizedCaseInsensitiveContains(term)
                    || (!hideFilenames && sample.name.localizedCaseInsensitiveContains(term))
            }
            let kind = Kind(identifier: file.typeIdentifier, live: file.motionID != nil)
            if matches[kind] == nil { matches[kind] = file.kind.localizedCaseInsensitiveContains(term) }
            return matches[kind] == true || (!hideFilenames && file.name.localizedCaseInsensitiveContains(term))
        }
    }
}

private let fixtures = [
    ("Blue hour", "sea coast sailboat blue"), ("Lemon grove", "fruit garden yellow"),
    ("The breakers", "sea coast wave blue"), ("Blue shutters", "town window blue"),
    ("Evening walk", "beach friends sunset sea"), ("First coffee", "morning coffee table"),
    ("Bike ride", "town bicycle black white"), ("The headland", "sea coast hills blue"),
    ("Quiet sky", "sunset cloud sea"), ("Poppy field", "poppies red flowers"),
    ("Through the arch", "architecture town sea"), ("Night ferry", "night boat moon")
]

private func fixture(_ id: Int) -> (name: String, keywords: String) {
    guard fixtures.indices.contains(id - 1) else { return ("Private item", "") }
    let (name, tags) = fixtures[id - 1]
    return (name, tags + (id == 3 ? " video" : " photo"))
}
