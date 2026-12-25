import SwiftUI

struct LibraryView: View {
    let tab: LibraryTab
    let library: SampleLibrary
    private var samples: [Int] { library.samples }
    private var folders: [String: [Int]] { library.folders }
    private var hideFilenames: Bool { library.hideFilenames }
    let lock: () -> Void
    let add: () -> Void

    private enum Page: Hashable, Identifiable {
        case folder(String), search, select([Int]), move, viewer([Int], Int), export([Int]), trash
        var id: Self { self }
    }

    @State private var cover: Page?
    @State private var path: [Page] = []
    @State private var filter = "All"
    @State private var query = ""
    @State private var selection: Set<Int> = []
    @State private var creatingFolder = false
    @State private var folderName = ""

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
        .fullScreenCover(item: $cover, onDismiss: clearPresentation) { first in
            NavigationStack(path: $path) {
                destination(first)
                    .navigationDestination(for: Page.self) { destination($0) }
            }
            .disabled(library.saving)
        }
    }

    private func clearPresentation() {
        path = []
        selection = []
        query = ""
        creatingFolder = false
        folderName = ""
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

    private func destination(_ page: Page) -> some View {
        Group {
            switch page {
            case .folder(let name): files(in: name)
            case .search: search
            case .trash: TrashView(library: library, close: back)
            case .select(let ids): select(ids)
            case .move: folderList(moving: true)
            case .export(let ids):
                ExportReview(ids: ids, library: library, close: back)
            case .viewer(let ids, let index):
                ItemViewer(ids: ids, library: library, index: index, back: back, removed: { cover = nil }, export: { open(.export([$0])) })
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
        let days = [("Today", 10...12), ("Sat, 12 July", 1...3), ("Fri, 11 July", 4...6), ("Thu, 10 July", 7...9)]
        let children = folder.map { library.catalog.children(of: $0) } ?? []
        let imported = visible.filter { library.media[$0] != nil }
        let groups = [("Imported", imported)] + days.map { title, range in (title, visible.filter(range.contains)) }
        let ordered = groups.flatMap { $0.1 }
        assert(ordered.count == visible.count && Set(ordered) == Set(visible))
        return libraryPage(bottom: folder == nil ? 170 : 40) {
            bar(hasBack: folder != nil) {
                if folder == nil {
                    Button { open(.trash) } label: {
                        Image(systemName: "trash").frame(width: 44, height: 44)
                            .background(.white, in: Circle())
                    }
                    .accessibilityLabel("Trash")
                    .accessibilityValue("\(library.trash.count) items")
                }
                chip("Select", size: 15) {
                    selection = []
                    open(.select(ordered))
                }
                .disabled(ordered.isEmpty)
                .opacity(ordered.isEmpty ? 0.35 : 1)
                RoundButton(name: "Search", icon: "magnifying-glass") {
                    query = ""
                    open(.search)
                }
                RoundButton(name: "Lock now", icon: "lock-simple", action: lock)
            }
            heading(folder ?? "your files.", subtitle: "Only in this vault.")
            chips(["All", "Photos", "Videos", "Favorites", "Other", "Audio"] +
                  (library.unavailable.isEmpty ? [] : ["Unavailable"]), active: filter) { filter = $0 }
                .padding(.bottom, 6)
            if !children.isEmpty {
                folderGrid(children, moving: false, parent: folder)
                    .padding(.bottom, 12)
            }
            ForEach(groups, id: \.0) { title, ids in
                if !ids.isEmpty {
                    Text(title)
                        .font(.dm(13)).foregroundStyle(Color.secondaryInk)
                        .padding(.horizontal, 7).padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    grid(ids, scope: ordered)
                }
            }
            if ordered.isEmpty && children.isEmpty {
                VStack(spacing: 12) {
                    Illustration(name: "file-search")
                    if filter != "All" {
                        Text("No matching files.")
                        Button("Show all files") { filter = "All" }
                    } else if folder != nil {
                        Text("No files yet. Select items in Files and choose Move to folder.")
                    } else {
                        Button("Add files", action: add)
                    }
                }
                .font(.dm(14)).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
        }
    }

    private var search: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = samples.filter { id in
            if term.isEmpty { return true }
            let keywords = library.media[id]?.kind ?? fixture(id).keywords
            return keywords.localizedCaseInsensitiveContains(term)
                || (!hideFilenames && library.displayName(id).localizedCaseInsensitiveContains(term))
        }
        return libraryPage {
            bar(hasBack: true) { EmptyView() }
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
                grid(results, scope: results)
            }
        }
    }

    private func grid(_ ids: [Int], scope: [Int], selecting: Bool = false) -> some View {
        let favorites = library.favorites
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
            ForEach(ids, id: \.self) { id in
                let selected = selection.contains(id)
                Button {
                    if selecting {
                        if selected { selection.remove(id) } else { selection.insert(id) }
                    } else if let index = scope.firstIndex(of: id) {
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
                .accessibilityValue([library.media[id]?.kind ?? (id == 3 ? "Video poster" : "Photo"),
                                     favorites.contains(id) ? "Favorite" : nil,
                                     library.hasUnavailablePart(id) ? "Original unavailable" : nil].compactMap { $0 }.joined(separator: ", "))
                .accessibilityAddTraits(selecting && selected ? .isSelected : [])
            }
        }
    }

    private func select(_ ids: [Int]) -> some View {
        let all = selection.count == ids.count
        return libraryPage {
            bar(hasBack: true) {
                MoveToTrashButton(library: library, items: selection) { cover = nil }
                chip(all ? "Clear" : "Select all", size: 15) { selection = all ? [] : Set(ids) }
            }
            heading("\(selection.count) selected.", face: selection.isEmpty ? "curious" : "happy")
            grid(ids, scope: ids, selecting: true)
            Spacer(minLength: 16)
            VStack(spacing: 0) {
                Button("Share selection") { open(.export(ids.filter(selection.contains))) }
                    .buttonStyle(VaultActionStyle())
                    .accessibilityIdentifier("export.selection")
                    .accessibilityHint("Review originals before exporting to Files")
                Button("Move to folder") { open(.move) }
                    .font(.dm(14, .medium)).frame(minHeight: 44)
                    .opacity(selection.isEmpty ? 0.35 : 1)
            }
            .disabled(selection.isEmpty)
            .frame(maxWidth: .infinity)
        }
    }

    private func folderList(moving: Bool) -> some View {
        let name = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let duplicate = folders.keys.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
        let full = folders.count >= LibraryCatalog.folderLimit
        let tooLong = name.utf8.count > LibraryCatalog.folderNameLimit
        let disabled = name.isEmpty || duplicate || full || tooLong
        return libraryPage(bottom: moving ? 40 : 126) {
            bar(hasBack: moving) {
                RoundButton(name: "New folder", icon: "folder-plus") {
                    folderName = ""
                    creatingFolder.toggle()
                }
            }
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

    private func bar<Actions: View>(hasBack: Bool, @ViewBuilder actions: () -> Actions) -> some View {
        HStack(spacing: 8) {
            if hasBack { RoundButton(name: "Back", icon: "caret-left", action: back) }
            Spacer(minLength: 0)
            actions()
        }
        .frame(minHeight: 50).padding(.bottom, 14)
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
            .padding(.horizontal, 15).frame(minHeight: 42)
            .background(selected ? Color.black : .white, in: Capsule())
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
    @State var index: Int
    let back: () -> Void
    let removed: () -> Void
    let export: (Int) -> Void

    @State private var notice = ""
    @State private var toast = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var item: Int { ids[index] }
    private var saved: Bool { library.favorites.contains(item) }
    private func name(_ id: Int) -> String { library.displayName(id) }

    @State private var immersive = false
    @Environment(\.verticalSizeClass) private var verticalSize

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(max(0, index - 1)..<min(ids.count, index + 2), id: \.self) { position in
                    MediaPreview(library: library, id: ids[position], viewing: position == index,
                                 immersive: immersive, toggleControls: {
                        if position == index {
                            toast = ""
                            immersive.toggle()
                        }
                    }, dismissPhoto: back)
                    .tag(position)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
            if !immersive {
                VStack(spacing: 0) {
                    header
                    Spacer(minLength: 0)
                    footer
                }
                .transition(.opacity)
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(immersive ? .hidden : .automatic)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: immersive)
        .onChange(of: index) { _, _ in
            toast = ""
            if library.media[item]?.isImage == false || library.hasUnavailablePart(item) { immersive = false }
        }
        .accessibilityAction(.escape) { back() }
        .alert(library.media[item] == nil ? "Sample preview" : "Item details",
               isPresented: Binding(get: { !notice.isEmpty }, set: { if !$0 { notice = "" } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(notice) }
        .overlay(alignment: .bottom) {
            if !toast.isEmpty && !immersive {
                HStack(spacing: 10) {
                    Image("toast-favorite").resizable().scaledToFit().frame(width: 28, height: 31)
                        .accessibilityHidden(true)
                        .keyframeAnimator(initialValue: CGFloat.zero, repeating: false) { [reduceMotion] view, height in
                            view.offset(y: reduceMotion ? 0 : height)
                        } keyframes: { _ in
                            CubicKeyframe(-6, duration: 0.2)
                            CubicKeyframe(0, duration: 0.3)
                        }
                    Text(toast).font(.dm(13)).foregroundStyle(.white)
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
                .background(Color.ink, in: .rect(cornerRadius: 22))
                .padding(.bottom, 142).allowsHitTesting(false)
                .task(id: toast) {
                    AccessibilityNotification.Announcement(toast).post()
                    try? await Task.sleep(for: .seconds(2.4))
                    if !Task.isCancelled { toast = "" }
                }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: toast)
    }

    private func viewerButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 20, weight: .medium))
                .frame(width: 44, height: 44).contentShape(Circle())
        }
        .buttonStyle(.plain).accessibilityLabel(title)
        .modifier(ViewerGlass())
    }

    private var header: some View {
        HStack(spacing: 12) {
            viewerButton("Back", symbol: "chevron.left", action: back)
            VStack(spacing: 2) {
                Text(name(item)).font(.dm(16, .bold)).lineLimit(1).truncationMode(.middle)
                Text("\(index + 1) of \(ids.count)").font(.dm(12, .medium)).monospacedDigit()
                    .foregroundStyle(.white.opacity(0.85))
            }
            .foregroundStyle(.white).shadow(radius: 3)
            .frame(maxWidth: .infinity)
            viewerButton("Item details", symbol: "info.circle") {
                let details = library.media[item]?.kind ?? (item == 3 ? "Synthetic video poster" : "Synthetic photo")
                notice = "\(name(item))\n\(details) · \(library.displaySize(item))"
            }
        }
        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 18)
        .background(LinearGradient(colors: [.black.opacity(0.72), .clear], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea(edges: .top).allowsHitTesting(false))
    }

    private var filmstrip: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 4) {
                    ForEach(ids.indices, id: \.self) { position in
                        let selected = index == position
                        Button { index = position } label: {
                            MediaPreview(library: library, id: ids[position], mode: .fill, compact: true)
                                .frame(width: 38, height: 38).clipShape(.rect(cornerRadius: 5))
                                .overlay {
                                    if selected {
                                        RoundedRectangle(cornerRadius: 7).stroke(.white, lineWidth: 2).padding(-2)
                                    }
                                }
                                .opacity(selected ? 1 : 0.72)
                                .scaleEffect(selected ? 1.06 : 0.9)
                                .frame(width: 44, height: 48).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(name(ids[position]))
                        .accessibilityIdentifier("viewer.thumbnail.\(position)")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .id(position)
                    }
                }
                .padding(.horizontal, 10)
            }
            .frame(height: 48)
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.center)
            .onChange(of: index, initial: true) { _, i in reader.scrollTo(i, anchor: .center) }
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if library.hasUnavailablePart(item) {
                Text(library.survivingPart(of: item) != nil ?
                     "Part of this Live Photo is unavailable. Choose Share to review the remaining file." :
                     "An original is missing or damaged. Keep earlier backups and recheck in Vault storage.")
                    .font(.dm(14)).padding(.horizontal).foregroundStyle(.white)
            }
            if item == 3 {
                Text("Video poster · preview only").font(.dm(14, .medium)).foregroundStyle(.white)
            }
            if ids.count > 1 && verticalSize != .compact { filmstrip }
            HStack(spacing: 0) {
                tool(saved ? "heart.fill" : "heart", saved ? "Saved" : "Favorite") {
                    let id = item, removing = saved
                    Task {
                        let changed = await library.change { catalog in
                            if removing { catalog.favorites.remove(id) }
                            else { catalog.favorites.insert(id) }
                        }
                        if changed { toast = removing ? "Removed from Favorites" : "Added to Favorites" }
                    }
                }
                .accessibilityHint(saved ? "Remove from Favorites" : "Add to Favorites")
                tool("square.and.arrow.up", "Share") { export(item) }
                    .accessibilityIdentifier("export.viewer")
                    .accessibilityHint("Review the original before exporting to Files")
                MoveToTrashButton(library: library, items: [item], done: removed)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .modifier(ViewerGlass())
            .frame(maxWidth: 340).padding(.horizontal, 24)
        }
        .padding(.top, 20).padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea(edges: .bottom).allowsHitTesting(false))
    }

    private func tool(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 19)).frame(height: 22)
                Text(title).font(.dm(11, .medium))
            }
            .frame(maxWidth: .infinity, minHeight: 51).contentShape(Rectangle())
        }
    }
}

private struct ViewerGlass: ViewModifier {
    func body(content: Content) -> some View {
        Group {
            if #available(iOS 26, *) {
                content.glassEffect(.regular, in: Capsule())
            } else {
                content.background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.2), lineWidth: 0.5))
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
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
            VStack(spacing: 3) {
                Image(systemName: "trash").font(.system(size: 19)).frame(height: 22)
                Text("Delete").font(.dm(11, .medium))
            }
            .frame(maxWidth: .infinity, minHeight: 51)
            .contentShape(Rectangle())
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
    @State private var selection: Set<Int> = []
    @State private var confirming = false
    @State private var failed = false

    var body: some View {
        let items = library.catalog.samples.filter(library.trash.contains)
        let all = selection.count == items.count
        return libraryPage {
            HStack {
                RoundButton(name: "Back", icon: "caret-left", action: close)
                Spacer()
                if !items.isEmpty {
                    chip(all ? "Clear" : "Select all") { selection = all ? [] : Set(items) }
                }
            }.padding(.bottom, 14)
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
        .safeAreaInset(edge: .bottom) {
            if !items.isEmpty {
                HStack {
                    Button("Restore (\(selection.count))") { apply(permanent: false) }
                        .accessibilityIdentifier("trash.restore")
                    Spacer()
                    Button("Delete forever", role: .destructive) { confirming = true }
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("trash.purge")
                }
                .buttonStyle(.plain).font(.dm(16, .semibold))
                .disabled(selection.isEmpty || library.saving)
                .opacity(selection.isEmpty ? 0.4 : 1)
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
