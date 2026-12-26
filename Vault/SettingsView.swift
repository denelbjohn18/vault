import SwiftUI

struct SettingsView: View {
    @Bindable var library: SampleLibrary
    @Bindable var session: VaultSession
    let back: () -> Void
    private enum Page: String, Identifiable {
        case privacy, guide, notice, storage
        var id: String { rawValue }
    }
    @State private var page: Page?
    @State private var message: String?
    @State private var checking = false
    @State private var checkResult = ""

    var body: some View {
        VStack(spacing: 0) {
            VaultToolbar {
                RoundButton(name: "Back", icon: "caret-left", action: back)
                Spacer()
                RoundButton(name: "Lock now", icon: "lock-simple", action: session.lock)
            }
            VaultPage(bottom: 126) {
                PageTitle(text: "vault settings.", face: "curious")
                subtitle("Manage access, backups and local storage.")
                panel {
                    row("shield-check", "Privacy & locking") { page = .privacy }
                    row("archive", "Backup & restore") { session.showBackup() }
                    row("hard-drives", "Vault storage") {
                        checkResult = ""
                        page = .storage
                    }
                    row("key", "Recovery words") {
                        message = "Recovery words are shown during setup only. Choose Recover on the lock screen to use them."
                    }
                    row("dots-nine", "Change pattern") { session.showRecovery() }
                    row("info", "Offline guide") { page = .guide }
                    row("shield-check", "Privacy and deletion") { page = .notice }
                }
                Spacer(minLength: 22)
                Button("Lock vault", action: session.lock).buttonStyle(VaultActionStyle())
            }
        }
        .alert("Vault", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: { Text(message ?? "") }
        .fullScreenCover(item: $page) { selection in
            if selection == .notice {
                PrivacyNotice()
            } else {
                VStack(spacing: 0) {
                    VaultToolbar {
                        RoundButton(name: "Back", icon: "caret-left") { page = nil }
                        Spacer()
                        RoundButton(name: "Lock now", icon: "lock-simple", action: session.lock)
                    }
                    VaultPage {
                        if selection == .storage { storage }
                        else if selection == .privacy { privacy }
                        else { guide }
                        Spacer(minLength: 20)
                        Button("Done") { page = nil }.buttonStyle(VaultActionStyle())
                    }
                }
                .disabled(library.saving && selection != .storage)
                .buttonStyle(.plain).font(.dm(15)).foregroundStyle(Color.ink)
            }
        }
    }

    @ViewBuilder private var storage: some View {
        let count = library.catalog.samples.count
        let capacity = "\(count.formatted()) of \(LibraryCatalog.itemLimit.formatted())"
        let total = library.lengths.values.reduce(0, +)
        let reclaimable = library.size(of: library.trash)
        PageTitle(text: "vault storage.").padding(.vertical, 20)
        panel {
            LabeledContent("Items including Trash", value: capacity)
                .modifier(SettingsRow())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Items including Trash")
                .accessibilityValue(capacity)
                .accessibilityIdentifier("storage.capacity")
            LabeledContent("Originals", value: ByteCountFormatter.string(fromByteCount: Int64(total), countStyle: .file))
                .modifier(SettingsRow())
            LabeledContent("In Trash", value: ByteCountFormatter.string(fromByteCount: Int64(reclaimable), countStyle: .file))
                .modifier(SettingsRow())
        }
        subtitle("A Live Photo counts as one item. Sizes are for original files before encryption. Open Trash from Files to restore items or permanently delete them.")
        Button(checking ? "Cancel check" : "Check originals") {
            checkResult = ""
            checking.toggle()
        }
        .buttonStyle(VaultActionStyle(light: true))
        .accessibilityIdentifier("storage.check")
        .disabled(count == 0)
        if checking { ProgressView().padding(.top, 12) }
        subtitle(checkResult.isEmpty ? "Verify every file, including Trash, without changing it. Keep Vault open until the check finishes." : checkResult)
            .task(id: checking) {
                guard checking else { return }
                do {
                    try await library.checkOriginals()
                    guard !Task.isCancelled, library.isUnlocked else { return }
                    let damaged = library.unavailable.count
                    checkResult = damaged == 0 ? "All originals verified." :
                        "\(damaged) missing or damaged files. Review Unavailable in Files and the warnings in Trash. Keep any earlier backups."
                } catch {
                    guard !Task.isCancelled, library.isUnlocked else { return }
                    checkResult = "Check interrupted. Unlock the device and try again. No files were changed."
                }
                checking = false
            }
            .onDisappear { checking = false }
    }

    @ViewBuilder private var privacy: some View {
        PageTitle(text: "privacy.").padding(.vertical, 20)
        panel {
            LabeledContent("Lock when idle") {
                Picker("Lock when idle", selection: $session.idleLimit) {
                    ForEach(VaultSession.IdleLimit.allCases, id: \.self) { limit in
                        Text(limit == .one ? "1 minute" : "\(limit.rawValue) minutes").tag(limit)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(minHeight: 44)
                .tint(Color.ink)
                .accessibilityIdentifier("privacy.idle")
            }
            .modifier(SettingsRow())
            Toggle("Hide filenames", isOn: preference(\.hideFilenames)).modifier(SettingsRow())
            Toggle("Hide folder covers", isOn: Binding(
                get: { library.catalog.hideCovers == true },
                set: { hidden in Task { await library.change { $0.hideCovers = hidden } } }
            )).modifier(SettingsRow())
            Toggle("Hide pattern trail", isOn: $session.hideTrail).modifier(SettingsRow())
        }
        .tint(Color.switchOn)
        subtitle("The idle timer and pattern trail apply to all vaults on this device. Only video recording pauses the timer. Switching apps locks open vaults immediately and can interrupt a transfer. During setup, you can leave the recovery words screen for up to 1 minute. Vault locks when it detects screen recording or mirroring. Screenshots are still possible.")
            .padding(.top, 12)
        Illustration(name: "privacy", height: 116)
    }

    @ViewBuilder private var guide: some View {
        PageTitle(text: "offline guide.").padding(.vertical, 20)
        guideSection("Opening a vault", "Each pattern opens its own vault. To create a separate one, choose Create a vault on the lock screen. An unknown pattern never erases your files.")
        guideSection("If you forget your pattern", "Tap Recover on the lock screen. Enter all nine words in order and set a new pattern. Keep the words away from the backup. They cannot bring back deleted files on their own.")
        guideSection("Recover deleted items", "Open Trash in Files, select items and choose Restore. Trash stays encrypted and uses space until you delete items permanently. New backups skip Trash. Previously saved copies are unchanged.")
        guideSection("Save a second copy", "In Backup & restore, enter your words and choose Save encrypted file. Use a separate drive. A Files provider may sync its folder. Choose Test a backup to check the saved file without changing this vault.")
        guideSection("Move to a new device", "Choose Restore a backup, select the file in Files and enter the words. Set a new pattern. Open your folders and originals before removing anything from the old device.")
        guideSection("Photos and camera", "Import downloaded items to stay offline. Originals remain in Photos or Files. A camera recording uses a protected temporary file before encryption. Import it before leaving Vault or it can be lost.")
        guideSection("Sharing an original", "Share → Export to Files creates unencrypted copies. They can include location, names and sound. A complete Live Photo exports as two files. If one part is damaged, use Check originals in Vault storage, then open the item and choose Share to review the remaining file. A motion video can still include sound. Anyone with the copies can open them.")
        guideSection("Your privacy", "Vault has no account or analytics. Locking hides your library. It does not erase it. Deleting the app can remove every local vault. Backups and exported files must be removed separately.")
    }

    private func guideSection(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.dm(17, .bold)).accessibilityAddTraits(.isHeader)
            Text(detail).font(.dm(15)).foregroundStyle(Color.secondaryInk)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
        .padding(.bottom, 10)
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
                Text(label).fixedSize(horizontal: false, vertical: true)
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
