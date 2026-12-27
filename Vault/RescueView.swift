import SwiftUI

// Deliberately separate from the editable library. Only a reviewed export
// (or a separately verified encrypted backup) can leave this screen.
struct RescueView: View {
    let library: SampleLibrary
    let session: VaultSession
    @State private var selected = Set<Int>()
    @State private var reviewing = false
    @State private var showTrash = false

    private var items: [Int] {
        showTrash ? library.catalog.samples.filter(library.trash.contains) : library.samples
    }

    var body: some View {
        VStack {
            VaultToolbar {
                Text("Rescue files").font(.dm(20, .bold))
                Spacer()
                RoundButton(name: "Lock now", icon: "lock-simple", action: session.lock)
            }
            Text("Read-only copy. Your local files stay unchanged. Exported originals are unencrypted.")
                .font(.dm(15)).padding(.horizontal)
            Button("Backup & restore", action: session.showBackup)
                .buttonStyle(VaultTextActionStyle())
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
                }
                .accessibilityAddTraits(selected.contains(id) ? .isSelected : [])
            }
            .listStyle(.plain)
            .overlay { if items.isEmpty { Text("No files here.") } }
            Button("Review export (\(selected.count))") { reviewing = true }
                .buttonStyle(VaultActionStyle()).disabled(selected.isEmpty)
                .padding()
        }
        .foregroundStyle(Color.ink)
        .background(Color.appCanvas.ignoresSafeArea())
        .fullScreenCover(isPresented: $reviewing) {
            ExportReview(ids: items.filter(selected.contains), library: library, lock: session.lock) {
                reviewing = false
            }
        }
    }
}
