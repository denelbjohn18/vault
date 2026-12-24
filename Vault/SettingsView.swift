import SwiftUI

struct SettingsView: View {
    @Bindable var library: SampleLibrary
    @Bindable var session: VaultSession
    let back: () -> Void
    @State private var page: Detail?
    @State private var message: String?

    private enum Detail: String, Identifiable {
        case privacy, backup
        var id: String { rawValue }
    }

    var body: some View {
        VaultPage(bottom: 126) {
            HStack {
                RoundButton(name: "Back", icon: "caret-left", action: back)
                Spacer()
                RoundButton(name: "Lock now", icon: "lock-simple", action: session.lock)
            }
            PageTitle(text: "vault settings.", face: "curious").padding(.top, 18)
            subtitle("Only for this vault.")
            panel {
                row("shield-check", "Privacy & locking") { page = .privacy }
                row("cloud", "Backup & restore", library.backupPreview ? "Preview" : "Off") { page = .backup }
                row("devices", "Sync this vault") { message = "Device sync is unavailable in this offline build." }
                row("hard-drives", "Vault storage") {
                    message = "\(library.samples.count) of 12 sample files added. No personal files are stored."
                }
                row("users", "Shared files") { message = "Sharing is unavailable in this offline build." }
                row("key", "Recovery words") {
                    message = "Recovery words are shown during setup only. Choose Recover on the lock screen to use them."
                }
                row("dots-nine", "Change pattern") { session.showRecovery() }
            }
            Spacer(minLength: 22)
            Button("Lock vault", action: session.lock).buttonStyle(VaultActionStyle())
        }
        .alert("Practice vault", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: { Text(message ?? "") }
        .fullScreenCover(item: $page) { detail in
            VaultPage {
                RoundButton(name: "Back", icon: "caret-left") { page = nil }
                    .frame(maxWidth: .infinity, alignment: .leading)
                if detail == .privacy { privacy } else { backup }
                Spacer(minLength: 20)
                Button("Done") { page = nil }.buttonStyle(VaultActionStyle())
            }
            .disabled(library.saving)
            .buttonStyle(.plain).font(.dm(15)).foregroundStyle(Color.ink)
        }
    }

    @ViewBuilder private var privacy: some View {
        PageTitle(text: "privacy.").padding(.vertical, 20)
        panel {
            HStack {
                Image("icon-clock").resizable().frame(width: 22, height: 22).accessibilityHidden(true)
                Text("Auto-lock")
                Spacer()
                Text("Immediately").font(.dm(13)).foregroundStyle(Color.secondaryInk)
            }.modifier(SettingsRow())
            Toggle("Hide filenames", isOn: preference(\.hideFilenames)).modifier(SettingsRow())
            Toggle("Hide pattern trail", isOn: $session.hideTrail).modifier(SettingsRow())
            HStack {
                Text("Duress pattern")
                Spacer()
                Text("Unavailable").font(.dm(13)).foregroundStyle(Color.secondaryInk)
            }.modifier(SettingsRow())
        }
        .tint(Color.switchOn)
        subtitle("The pattern trail setting applies to the shared lock screen. Locking happens when the app enters the background.")
            .padding(.top, 12)
        Illustration(name: "privacy", height: 116)
    }

    @ViewBuilder private var backup: some View {
        PageTitle(text: "backup & restore.").padding(.top, 18)
        subtitle("Only this vault.")
        Illustration(name: library.backupPreview ? "backup-enabled" : "backup")
        panel {
            Toggle(isOn: preference(\.backupPreview)) {
                VStack(alignment: .leading) {
                    Text("Encrypted iCloud backup")
                    Text("Sample setting").font(.dm(12)).foregroundStyle(Color.secondaryInk)
                }
            }
            .tint(Color.switchOn).modifier(SettingsRow())
        }
        subtitle("This preference is saved locally. The preview never uploads data or makes a backup.")
            .padding(.top, 12)
        panel {
            row("clock-counter-clockwise", "Recover with words") { session.showRecovery() }
        }
    }

    private func preference(_ key: WritableKeyPath<LibraryCatalog, Bool>) -> Binding<Bool> {
        Binding(get: { library.catalog[keyPath: key] }, set: { enabled in
            Task { await library.change { $0[keyPath: key] = enabled } }
        })
    }

    private func subtitle(_ text: String) -> some View {
        Text(text).foregroundStyle(Color.secondaryInk).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 5).padding(.bottom, 18)
    }

    private func panel<Rows: View>(@ViewBuilder rows: () -> Rows) -> some View {
        VStack(spacing: 2, content: rows).clipShape(RoundedRectangle(cornerRadius: 22))
    }

    private func row(_ icon: String, _ label: String, _ value: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image("icon-" + icon).resizable().frame(width: 22, height: 22).accessibilityHidden(true)
                Text(label)
                Spacer()
                if let value { Text(value).font(.dm(13)).foregroundStyle(Color.secondaryInk) }
                Image("icon-caret-right").resizable().frame(width: 15, height: 15)
                    .foregroundStyle(Color.secondaryInk).accessibilityHidden(true)
            }
            .modifier(SettingsRow())
        }
    }
}

private struct SettingsRow: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.dm(15, .medium)).padding(.horizontal, 15).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 55)
            .background(.white, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
    }
}
