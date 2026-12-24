import SwiftUI

enum LibraryTab: String, CaseIterable {
    case files = "Files", folders = "Folders", settings = "Settings"

    var icon: String {
        switch self {
        case .files: "images"
        case .folders: "folder"
        case .settings: "gear-six"
        }
    }
}

struct LibraryRoot: View {
    @Bindable var library: SampleLibrary
    let session: VaultSession
    @State private var tab: LibraryTab = .files
    @State private var importing = false
    let firstVisit: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaqueDock

    var body: some View {
        ZStack(alignment: .bottom) {
            if firstVisit && library.samples.isEmpty {
                empty
            } else {
                LibraryView(tab: tab, library: library, lock: session.lock, add: { importing = true })
                    .opacity(tab == .settings ? 0 : 1)
                    .allowsHitTesting(tab != .settings)
                    .accessibilityHidden(tab == .settings)
                if tab == .settings {
                    SettingsView(library: library, session: session, back: { tab = .files })
                }
                dock.padding(.bottom, 4)
            }
        }
        .background(Color.appCanvas.ignoresSafeArea())
        .disabled(library.saving)
        .onChange(of: library.writeFailed) { _, failed in
            if failed {
                session.lock()
                session.notice = "The last change couldn’t be saved. Unlock to review the stored version."
            }
        }
        .fullScreenCover(isPresented: $importing) {
            SampleImportView(existing: library.samples, folders: library.folders.keys.sorted()) { ids, folder in
                try await library.add(ids, to: folder)
                tab = .files
            } importMedia: { sources, folder in
                try await library.importMedia(sources, to: folder)
                tab = .files
            } close: {
                importing = false
            }
        }
    }

    private var empty: some View {
        VaultPage {
            RoundButton(name: "Lock now", icon: "lock-simple", action: session.lock)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Spacer(minLength: 16)
            Text("all yours.").font(.dm(33, .heavy)).tracking(-0.95)
                .accessibilityAddTraits(.isHeader)
            Text("Your first vault is empty.").foregroundStyle(Color.secondaryInk).padding(.top, 16)
            Illustration(name: "first-import", height: 206)
            Spacer(minLength: 16)
            Button("Add your first items") { importing = true }.buttonStyle(VaultActionStyle())
        }
    }

    private var dock: some View {
        VStack(spacing: 8) {
            if tab == .files {
                Button { importing = true } label: {
                    Image("icon-plus").resizable().frame(width: 26, height: 26)
                        .foregroundStyle(.white).frame(width: 56, height: 45)
                        .background(Color.ink, in: Capsule())
                }
                .accessibilityLabel("Add items")
            }
            HStack(spacing: 0) {
                ForEach(LibraryTab.allCases, id: \.self) { item in
                    Button { tab = item } label: {
                        VStack(spacing: 3) {
                            Image("icon-" + item.icon).resizable().frame(width: 21, height: 21)
                                .accessibilityHidden(true)
                            Text(item.rawValue).font(.dm(10, .medium))
                        }
                        .frame(maxWidth: .infinity, minHeight: 53)
                        .background(Color.ink.opacity(tab == item ? 0.067 : 0), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .accessibilityLabel(item.rawValue)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }
            .padding(4)
            .background(.white.opacity(opaqueDock ? 1 : 0.85), in: Capsule())
            .background(.thinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.white))
        }
        .shadow(color: .black.opacity(0.08), radius: 14, y: 7)
        .padding(.horizontal, 21)
        .frame(maxWidth: 560)
    }
}
