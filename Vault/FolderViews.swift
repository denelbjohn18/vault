import SwiftUI

struct FolderBrowser: View {
    let library: SampleLibrary
    let moving: Bool
    let back: () -> Void
    let lock: () -> Void
    let open: (String) -> Void
    @State private var creating = false
    @State private var query = ""

    var body: some View {
        let catalog = library.catalog
        let canSearch = catalog.folders.count > 6
        let term = canSearch ? query.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let names = moving || !term.isEmpty
            ? catalog.folders.keys.filter { term.isEmpty || $0.localizedCaseInsensitiveContains(term) }.sorted()
            : catalog.children(of: nil)
        VStack(spacing: 0) {
            VaultToolbar {
                if moving { RoundButton(name: "Back", icon: "caret-left", action: back) }
                Spacer()
                if !catalog.folders.isEmpty {
                    RoundButton(name: "New folder", icon: "folder-plus") { creating = true }
                }
                RoundButton(name: "Lock now", icon: "lock-simple", action: lock)
            }
            VaultPage(bottom: moving ? 40 : 126) {
                LibraryHeading(title: moving ? "move to." : "folders.", count: names.count, noun: "folder")
                if canSearch {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").accessibilityHidden(true)
                        TextField("Search folders", text: $query).autocorrectionDisabled().submitLabel(.search)
                        if !query.isEmpty {
                            Button { query = "" } label: {
                                Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                            }.accessibilityLabel("Clear search")
                        }
                    }
                    .font(.dm(16)).foregroundStyle(Color.secondaryInk)
                    .padding(.leading, 16).frame(minHeight: 48).background(.white, in: Capsule())
                    .padding(.bottom, 14)
                }
                if catalog.folders.isEmpty {
                    Spacer(minLength: 24)
                    FolderPlaceholder().frame(width: 150, height: 118)
                    Text(moving ? "Create a folder for your selection." : "Move items here from Files.")
                        .font(.dm(17, .medium)).multilineTextAlignment(.center).padding(.top, 18)
                    Button("New folder") { creating = true }
                        .buttonStyle(VaultActionStyle(narrow: true)).padding(.top, 20)
                    Spacer(minLength: 30)
                } else if names.isEmpty {
                    Text("No matching folders.").font(.dm(15)).foregroundStyle(Color.secondaryInk).padding(.top, 22)
                } else {
                    FolderGrid(library: library, names: names, moving: moving,
                               showPath: moving || !term.isEmpty, lock: lock, open: open)
                }
            }
        }
        .foregroundStyle(Color.ink).buttonStyle(.plain)
        .background(Color.appCanvas.ignoresSafeArea())
        .sheet(isPresented: $creating) { FolderEditor(library: library, original: nil, lock: lock) }
        .onChange(of: canSearch) { _, enabled in if !enabled { query = "" } }
    }
}

struct LibraryHeading: View {
    let title: String
    let count: Int
    let noun: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            Text(title).font(.dm(33, .heavy)).tracking(-0.95)
                .lineLimit(2).truncationMode(.middle)
                .accessibilityAddTraits(.isHeader)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            if count > 0 {
                Text("\(count.formatted()) \(noun)\(count == 1 ? "" : "s")")
                    .font(.dm(15, .medium)).foregroundStyle(Color.secondaryInk)
                    .layoutPriority(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading).padding(.bottom, 16)
    }
}

struct FolderGrid: View {
    let library: SampleLibrary
    let names: [String]
    var moving = false
    var showPath = false
    let lock: () -> Void
    let open: (String) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var renaming: Target?
    @State private var deleting: Target?

    private struct Target: Identifiable {
        let id: String
    }

    var body: some View {
        let catalog = library.catalog
        let trash = library.trash
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
            ForEach(names, id: \.self) { key in
                let files = (catalog.folders[key] ?? []).filter { !trash.contains($0) }
                let children = catalog.children(of: key).count
                let name = showPath ? key : catalog.folderLabel(key)
                let detail = summary(files.count, children)
                Button { open(key) } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.appCanvas.opacity(0.55).aspectRatio(1.6, contentMode: .fit).overlay {
                            if catalog.hideCovers != true, let first = files.first {
                                MediaPreview(library: library, id: first, mode: .fill).id(first)
                            } else {
                                FolderPlaceholder().padding(.vertical, 22)
                            }
                        }.clipped().accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(name).font(.dm(16, .semibold)).lineLimit(2).truncationMode(.middle)
                            Text(detail).font(.dm(13)).foregroundStyle(Color.secondaryInk)
                        }
                        .multilineTextAlignment(.leading)
                        .padding(.leading, 13).padding(.trailing, moving ? 13 : 44)
                        .padding(.vertical, 11)
                    }
                    .background(.white).clipShape(.rect(cornerRadius: 19))
                    .contentShape(.rect(cornerRadius: 19))
                }
                .buttonStyle(.plain).accessibilityLabel(name).accessibilityValue(detail)
                .overlay(alignment: .bottomTrailing) {
                    if !moving {
                        Menu {
                            Button("Rename", systemImage: "pencil") { renaming = Target(id: key) }
                            Button("Delete folder", systemImage: "trash", role: .destructive) {
                                deleting = Target(id: key)
                            }
                        } label: {
                            Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold))
                                .frame(width: 44, height: 52).contentShape(Rectangle())
                        }
                        .padding(.bottom, 5).accessibilityLabel("Options for \(name)")
                    }
                }
            }
        }
        .sheet(item: $renaming) { target in FolderEditor(library: library, original: target.id, lock: lock) }
        .alert("Delete folder?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { target in
            Button("Delete folder", role: .destructive) {
                Task { await library.change { $0.removeFolder(target.id) } }
            }
            Button("Cancel", role: .cancel) {}
        } message: { target in
            let name = catalog.folderLabel(target.id)
            let tree = catalog.folderTree(target.id)
            Text(tree.count > 1
                 ? "“\(name)” and its subfolders will be removed. All files stay in the vault. Trash is unchanged."
                 : "“\(name)” will be removed. All files stay in the vault. Trash is unchanged.")
        }
    }

    private func summary(_ items: Int, _ children: Int) -> String {
        let files = items == 1 ? "1 item" : "\(items) items"
        guard children > 0 else { return items == 0 ? "Empty" : files }
        let folders = children == 1 ? "1 folder" : "\(children) folders"
        return items == 0 ? folders : "\(files) · \(folders)"
    }
}

struct FolderPlaceholder: View {
    var body: some View {
        Image(systemName: "folder.fill").resizable().scaledToFit()
            .foregroundStyle(Color.ink.opacity(0.13))
            .overlay {
                Image("face-curious").resizable().scaledToFit().padding(.vertical, 12).offset(y: 4)
            }
            .accessibilityHidden(true)
    }
}

private struct FolderEditor: View {
    let library: SampleLibrary
    let original: String?
    let lock: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focused: Bool
    @State private var input = ""

    var body: some View {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let initial = original.map(library.catalog.folderLabel)
        let result = Result { try library.catalog.editingFolder(original, name: name) }
        let disabled = name.isEmpty || name == initial || (try? result.get()) == nil || library.saving
        VStack(spacing: 0) {
            VaultToolbar {
                Button("Cancel") { dismiss() }.buttonStyle(VaultTextActionStyle(size: 16))
                Spacer()
                RoundButton(name: "Lock now", icon: "lock-simple", action: lock)
            }
            VaultPage(bottom: 20) {
                PageTitle(text: original == nil ? "new folder." : "rename folder.")
                TextField("Folder name", text: $input)
                    .font(.dm(17)).padding(.horizontal, 18).frame(minHeight: 54)
                    .background(.white, in: Capsule()).padding(.top, 18)
                    .focused($focused).autocorrectionDisabled().submitLabel(.done)
                    .onSubmit { if !disabled { save(name) } }
                if !name.isEmpty, case .failure(let error) = result, let issue = error as? LibraryCatalog.FolderNameError {
                    Text(issue.rawValue).font(.dm(14)).foregroundStyle(Color.secondaryInk).padding(.top, 8)
                }
                Button(original == nil ? "Create folder" : "Rename folder") { save(name) }
                    .buttonStyle(VaultActionStyle()).disabled(disabled).padding(.top, 20)
            }
        }
        .foregroundStyle(Color.ink)
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(322), .large])
        .onAppear { input = initial ?? ""; focused = true }
    }

    private func save(_ name: String) {
        Task {
            guard let next = try? library.catalog.editingFolder(original, name: name) else { return }
            if await library.change({ $0 = next }) { dismiss() }
        }
    }
}
