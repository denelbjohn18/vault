import SwiftUI

struct SettingsView: View {
    @Bindable var library: SampleLibrary
    @Bindable var session: VaultSession
    private enum Page: String, Identifiable {
        case privacy, guide, notice, storage
        var id: String { rawValue }
    }
    @State private var page: Page?
    @State private var checking = false
    @State private var checkResult = ""

    var body: some View {
        VStack(spacing: 0) {
            VaultToolbar {
                Image("face-curious").resizable().scaledToFit().frame(width: 40, height: 40)
                    .accessibilityHidden(true)
                Spacer()
                RoundButton(name: "Lock now", icon: "lock-simple", action: session.lock)
            }
            .zIndex(1)
            VaultPage(bottom: 126) {
                PageTitle(text: "vault settings.")
                settingsSection("Access")
                settingsGroup {
                    settingsLink("shield-check", "Privacy & locking", "Locks after \(session.idleLimit.label) of inactivity") {
                        page = .privacy
                    }
                    Divider().padding(.leading, 54)
                    settingsLink("dots-nine", "Change pattern", "You’ll need your 9 recovery words") {
                        session.showPatternChange()
                    }
                }
                settingsSection("Files & backups")
                settingsGroup {
                    settingsLink("archive", "Backup & restore", "Save, test or restore a backup") {
                        session.showBackup()
                    }
                    Divider().padding(.leading, 54)
                    settingsLink("hard-drives", "Vault storage", storageSummary) {
                        checkResult = ""
                        page = .storage
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        guideLink
                        Circle().frame(width: 3, height: 3).accessibilityHidden(true)
                        privacyLink
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    VStack(spacing: 0) {
                        guideLink
                        privacyLink
                    }
                }
                .buttonStyle(VaultTextActionStyle())
                .foregroundStyle(Color.secondaryInk)
                .padding(.top, 18)
            }
        }
        .fullScreenCover(item: $page) { selection in
            if selection == .notice {
                PrivacyNotice(lock: session.lock)
            } else {
                VStack(spacing: 0) {
                    VaultToolbar {
                        RoundButton(name: "Back", icon: "caret-left") { page = nil }
                        Spacer()
                        RoundButton(name: "Lock now", icon: "lock-simple", action: session.lock)
                    }
                    .zIndex(1)
                    VaultPage {
                        if selection == .storage {
                            VStack(spacing: 0) { storage }
                                .task(id: checking) { await checkFiles() }
                                .onDisappear { checking = false }
                        } else if selection == .privacy { privacy }
                        else { OfflineGuide() }
                    }
                }
                .disabled(library.saving && selection != .storage)
                .buttonStyle(.plain).font(.dm(15)).foregroundStyle(Color.ink)
            }
        }
    }

    private var guideLink: some View {
        Button("Offline guide") { page = .guide }
    }

    private var privacyLink: some View {
        Button("Privacy and deletion") { page = .notice }
    }

    private var originalsSize: String {
        let total = library.lengths.values.reduce(0, +)
        return ByteCountFormatter.string(fromByteCount: Int64(total), countStyle: .file)
    }

    private var storageSummary: String {
        let count = library.catalog.samples.count
        guard count > 0 else { return "No items in this vault" }
        let items = count == 1 ? "1 item" : "\(count.formatted()) items"
        return "\(items) · \(originalsSize)" + (library.trash.isEmpty ? "" : " including Trash")
    }

    @ViewBuilder private var storage: some View {
        let count = library.catalog.samples.count
        let capacity = "\(count.formatted()) of \(LibraryCatalog.itemLimit.formatted())"
        let reclaimable = library.size(of: library.trash)
        PageTitle(text: "vault storage.")
        settingsGroup {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(count == 0 ? "0 KB" : originalsSize)
                        .font(.dm(38, .heavy)).monospacedDigit()
                    Text("Originals before encryption").font(.dm(14)).foregroundStyle(Color.secondaryInk)
                }
                Spacer()
                Image("face-focused").resizable().scaledToFit().frame(width: 40, height: 40)
                    .accessibilityHidden(true)
            }
            .padding(20)
            Divider().padding(.horizontal, 20)
            LabeledContent("Items including Trash", value: capacity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Items including Trash")
                .accessibilityValue(capacity)
                .accessibilityIdentifier("storage.capacity")
                .padding(.horizontal, 20).padding(.top, 18)
            LabeledContent("In Trash", value: reclaimable == 0 ? "0 KB" :
                ByteCountFormatter.string(fromByteCount: Int64(reclaimable), countStyle: .file))
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 20)
        }
        .font(.dm(15, .medium))
        .padding(.top, 24)
        if !library.trash.isEmpty {
            note("Open Trash in Files to restore items or delete them permanently.")
        }
        if count > 0 {
            settingsSection("File integrity")
            settingsGroup {
                VStack(spacing: 18) {
                    if checking { ProgressView() }
                    Text(checkStatus)
                        .font(.dm(15)).foregroundStyle(Color.secondaryInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(checking ? "Cancel check" : "Check originals") {
                        checkResult = ""
                        checking.toggle()
                    }
                    .buttonStyle(VaultActionStyle())
                    .accessibilityIdentifier("storage.check")
                }
                .padding(20)
            }
        } else {
            note("Add files to this vault to check their originals.")
        }
    }

    private var checkStatus: String {
        if checking { return "Checking originals… Keep Vault open." }
        if !checkResult.isEmpty { return checkResult }
        return "Find missing or damaged files, including those in Trash. Your files stay unchanged."
    }

    private func checkFiles() async {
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

    @ViewBuilder private var privacy: some View {
        PageTitle(text: "privacy & locking.")
        settingsSection("This vault")
        settingsGroup {
            Toggle(isOn: preference(\.hideFilenames)) {
                settingLabel("file", "Hide filenames")
            }
            .modifier(SettingsRow())
            Divider().padding(.leading, 54)
            Toggle(isOn: Binding(
                get: { library.catalog.hideCovers == true },
                set: { hidden in Task { await library.change { $0.hideCovers = hidden } } }
            )) {
                settingLabel("folder", "Hide folder covers")
            }
            .modifier(SettingsRow())
        }
        .tint(Color.switchOn)
        settingsSection("All vaults on this device")
        settingsGroup {
            LabeledContent {
                Picker("Lock when idle", selection: $session.idleLimit) {
                    ForEach(VaultSession.IdleLimit.allCases, id: \.self) { limit in
                        Text(limit.label).tag(limit)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(minHeight: 44)
                .tint(Color.ink)
                .accessibilityIdentifier("privacy.idle")
            } label: {
                settingLabel("clock", "Lock when idle")
            }
            .modifier(SettingsRow())
            Divider().padding(.leading, 54)
            Toggle(isOn: $session.hideTrail) {
                settingLabel("dots-nine", "Hide pattern trail")
            }
            .modifier(SettingsRow())
        }
        .tint(Color.switchOn)
        note("Switching apps locks Vault immediately. Recording a video pauses the idle timer.")
        Illustration(name: "privacy", height: 116).padding(.top, 24)
    }

    private func settingLabel(_ icon: String, _ title: String) -> some View {
        HStack(spacing: 14) {
            Image("icon-" + icon).resizable().frame(width: 24, height: 24).accessibilityHidden(true)
            Text(title).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func preference(_ key: WritableKeyPath<LibraryCatalog, Bool>) -> Binding<Bool> {
        Binding(get: { library.catalog[keyPath: key] }, set: { enabled in
            Task { await library.change { $0[keyPath: key] = enabled } }
        })
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.dm(14)).foregroundStyle(Color.secondaryInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4).padding(.top, 12)
    }
}

@MainActor
func settingsSection(_ title: String) -> some View {
    Text(title).font(.dm(15, .semibold)).foregroundStyle(Color.secondaryInk)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 4).padding(.top, 24).padding(.bottom, 9)
        .accessibilityAddTraits(.isHeader)
}

@MainActor
func settingsGroup<Rows: View>(@ViewBuilder rows: () -> Rows) -> some View {
    VStack(spacing: 0, content: rows)
        .background(.white, in: RoundedRectangle(cornerRadius: 22))
}

@MainActor
func settingsLink(_ icon: String, _ label: String, _ detail: String? = nil, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: 14) {
            Image("icon-" + icon).resizable().frame(width: 24, height: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.dm(16, .semibold))
                if let detail { Text(detail).font(.dm(13)).foregroundStyle(Color.secondaryInk) }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image("icon-caret-right").resizable().frame(width: 15, height: 15)
                .foregroundStyle(Color.secondaryInk).accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, detail == nil ? 14 : 16)
        .contentShape(Rectangle())
    }
    .accessibilityLabel(label)
    .accessibilityValue(detail ?? "")
}

private extension VaultSession.IdleLimit {
    var label: String { self == .one ? "1 minute" : "\(rawValue) minutes" }
}

private struct SettingsRow: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.dm(16, .medium)).padding(.horizontal, 16).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 62)
            .contentShape(Rectangle())
    }
}
