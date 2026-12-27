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
    private var tab: LibraryTab { session.libraryTab }
    @State private var importing = false
    @State private var completedFirstImport = false
    let firstVisit: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaqueDock

    var body: some View {
        ZStack(alignment: .bottom) {
            if firstVisit && !completedFirstImport && library.catalog.samples.isEmpty && library.folders.isEmpty {
                empty
            } else {
                LibraryView(tab: tab, library: library, lock: session.lock, add: { importing = true })
                    .opacity(tab == .settings ? 0 : 1)
                    .allowsHitTesting(tab != .settings)
                    .accessibilityHidden(tab == .settings)
                if tab == .settings {
                    SettingsView(library: library, session: session)
                }
                dock.padding(.bottom, 4)
            }
        }
        .background(Color.appCanvas.ignoresSafeArea())
        .disabled(library.saving)
        .onChange(of: library.needsBackup, initial: true) { _, missing in
            if missing && library.isUnlocked {
                session.notice = "Your vault opened, but its extra catalog copy is unavailable. Save a backup, check free space and reopen the vault to retry."
            }
        }
        .onChange(of: library.writeFailed) { _, failed in
            if failed {
                session.lock()
                session.notice = "The last change couldn’t be saved. Unlock to review the stored version."
            }
        }
        .fullScreenCover(isPresented: $importing) {
            SampleImportView(library: library, lock: session.lock) { importedFolder in
                completedFirstImport = true
                session.libraryTab = importedFolder ? .folders : .files
            } close: {
                importing = false
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 0) {
            VaultToolbar {
                Spacer()
                RoundButton(name: "Lock now", icon: "lock-simple", action: session.lock)
            }
            VaultPage {
                Spacer(minLength: 16)
                Text("all yours.").font(.dm(33, .heavy)).tracking(-0.95)
                    .accessibilityAddTraits(.isHeader)
                Text("Your first vault is empty.").foregroundStyle(Color.secondaryInk).padding(.top, 16)
                Illustration(name: "first-import", height: 206)
                Spacer(minLength: 16)
                Button("Add your first items") { importing = true }.buttonStyle(VaultActionStyle())
            }
            .multilineTextAlignment(.center)
        }
    }

    private var dock: some View {
        HStack(spacing: 12) {
            HStack(spacing: 0) {
                ForEach(LibraryTab.allCases, id: \.self) { item in
                    Button { session.libraryTab = item } label: {
                        VStack(spacing: 3) {
                            Image("icon-" + item.icon).resizable().frame(width: 21, height: 21)
                                .accessibilityHidden(true)
                            Text(item.rawValue).font(.dm(11, .medium)).lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity, minHeight: 49)
                        .background(Color.ink.opacity(tab == item ? 0.08 : 0), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .accessibilityLabel(item.rawValue)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }
            .padding(4)
            .background(Color.white.opacity(opaqueDock ? 1 : 0.85), in: Capsule())
            .background(.thinMaterial, in: Capsule())
            if tab == .files && !library.samples.isEmpty {
                Button { importing = true } label: {
                    Image("icon-plus").resizable().frame(width: 26, height: 26)
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(Color.ink, in: Circle())
                }
                .accessibilityLabel("Add items")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(Color.ink)
        .shadow(color: .black.opacity(0.08), radius: 14, y: 7)
        .padding(.horizontal, 21)
        .frame(maxWidth: 560)
    }
}
