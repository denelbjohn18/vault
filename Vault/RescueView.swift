import SwiftUI
import UniformTypeIdentifiers

// Deliberately separate from the editable library. Only a reviewed export
// (or a separately verified encrypted backup) can leave this screen.
struct RescueView: View {
    let library: SampleLibrary
    let session: VaultSession
    @State private var selected = Set<Int>()
    @State private var review: [Int]?
    @State private var showTrash = false
    @State private var exporting = false

    private var items: [Int] {
        showTrash ? library.catalog.samples.filter(library.trash.contains) : library.samples
    }

    var body: some View {
        if let review {
            ExportReview(ids: review, library: library, lock: session.lock) {
                self.review = nil
            }
        } else {
            browser
        }
    }

    private var browser: some View {
        let file = session.preparedFile
        return VStack {
            VaultToolbar {
                Text("Rescue files").font(.dm(20, .bold))
                Spacer()
                RoundButton(name: "Lock now", icon: "lock-simple", action: session.lock)
            }
            if library.fromArchive && !session.words.isEmpty {
                RescueCopyForm(session: session, selected: selected)
            } else {
                selection
            }
        }
        .foregroundStyle(Color.ink)
        .background(Color.appCanvas.ignoresSafeArea())
        .onChange(of: file?.id) { _, id in exporting = id != nil }
        .fileExporter(isPresented: $exporting, item: file, contentTypes: [.vaultBackup]) { result in
            if let file { session.finishFileExport(file.id, result: result) }
        } onCancellation: {
            if let file { session.finishFileExport(file.id, result: nil) }
        }
    }

    @ViewBuilder private var selection: some View {
        Text("Read-only copy. Your local files stay unchanged. Exported originals are unencrypted.")
            .font(.dm(15)).padding(.horizontal)
        if !library.fromArchive {
            Button("Backup & restore", action: session.showBackup)
                .buttonStyle(VaultTextActionStyle())
        }
        if !library.trash.isEmpty {
            Toggle("Show Trash only", isOn: $showTrash)
                .padding(.horizontal)
                .onChange(of: showTrash) { _, _ in selected.removeAll() }
        }
        List(items, id: \.self) { id in
            Button {
                if !selected.insert(id).inserted { selected.remove(id) }
            } label: {
                HStack {
                    Image(systemName: selected.contains(id) ? "checkmark.circle.fill" : "circle")
                    Text(library.hideFilenames ? "Private item \(id)" : library.media[id]?.name ?? "Sample-\(id).png")
                    Spacer()
                    Text(Int64(library.size(of: [id])), format: .byteCount(style: .file))
                        .font(.dm(13))
                }
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(selected.contains(id) ? .isSelected : [])
            .accessibilityIdentifier("rescue.item.\(id)")
        }
        .listStyle(.plain)
        .overlay { if items.isEmpty { Text("No files here.") } }
        if library.fromArchive && !showTrash {
            Button("Save encrypted selection", action: session.regenerate)
                .buttonStyle(VaultTextActionStyle()).disabled(selected.isEmpty)
                .accessibilityIdentifier("rescue.encrypted")
        }
        Button("Review export (\(selected.count))") {
            review = items.filter(selected.contains)
        }
        .buttonStyle(VaultActionStyle()).disabled(selected.isEmpty)
        .accessibilityIdentifier("rescue.export")
        .padding()
    }
}

private struct RescueCopyForm: View {
    let session: VaultSession
    let selected: Set<Int>
    @State private var confirming = false
    @State private var input = ""
    @FocusState private var editing: Bool

    var body: some View {
        VaultPage {
            Text("New encrypted backup").font(.dm(22, .bold))
            Text("Selected items (\(selected.count)) only. Folder names are left out. Save to a new file so you keep the original backup.")
                .font(.dm(15)).padding(.vertical)
            if confirming {
                Text("Confirm the new words in order.")
                RecoveryWordEntry(words: $input, editing: $editing, identifier: "rescue.confirm")
                Button("Save encrypted file") {
                    editing = false
                    session.saveRescueCopy(selected, confirmation: input)
                    input = ""
                }
                .buttonStyle(VaultActionStyle()).disabled(!RecoveryWords.validLength(input))
                Button("Review new words") { input = ""; confirming = false }
                    .buttonStyle(VaultTextActionStyle())
            } else {
                Text("Write down these new words. Keep them separate from the backup. You’ll need them to restore it as a separate vault.")
                    .font(.dm(16))
                Text(session.words).font(.dm(21, .bold)).privacySensitive().padding(.vertical)
                    .accessibilityIdentifier("rescue.words")
                Button("I saved the new words") { confirming = true }
                    .buttonStyle(VaultActionStyle())
            }
            Button("Cancel", action: session.cancelRescueCopy).buttonStyle(VaultTextActionStyle())
        }
        .multilineTextAlignment(.center)
    }
}
