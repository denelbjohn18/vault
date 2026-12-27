import SwiftUI
import UniformTypeIdentifiers

struct BackupView: View {
    let session: VaultSession
    let restoring: Bool
    @State private var saving = false
    @State private var estimatedBytes: UInt64?
    @State private var words = ""
    @State private var exporting = false
    @State private var importing = false
    @State private var request: UUID?
    @FocusState private var editing: Bool

    var body: some View {
        let file = session.preparedFile
        let testing = !restoring && session.selectedFile != nil
        VStack(spacing: 0) {
            VaultToolbar {
                RoundButton(name: "Back", icon: "caret-left", action: back)
                Spacer()
                if !restoring {
                    RoundButton(name: "Lock now", icon: "lock-simple", action: session.lock)
                }
            }
            .zIndex(1)
            VaultPage {
                if restoring || testing {
                    PageTitle(text: restoring ? "restore a backup." : "test a backup.")
                    if let source = session.selectedFile?.source {
                        Illustration(name: restoring ? "recovery-words" : "file-search", height: 116)
                            .padding(.vertical, 24)
                        selectedBackup(source)
                        entry
                        hint(restoring
                             ? "After verification, set a new pattern for a separate vault. Existing vaults stay unchanged."
                             : "Vault checks every file and temporarily restores one. Your vault and backup stay unchanged.")
                        Spacer(minLength: 24)
                        Button(restoring ? "Verify backup" : "Run backup test") {
                            editing = false
                            if restoring { session.verifyBackup(words: words) }
                            else { session.rehearseBackup(words: words) }
                            words = ""
                        }
                        .buttonStyle(VaultActionStyle())
                        .accessibilityIdentifier(restoring ? "backup.verify" : "backup.runTest")
                        .disabled(!RecoveryWords.validLength(words))
                        if restoring {
                            Button("Open read-only") {
                                editing = false
                                session.rescueBackup(words: words)
                                words = ""
                            }
                            .buttonStyle(VaultTextActionStyle())
                            .accessibilityIdentifier("backup.rescue")
                            .disabled(!RecoveryWords.validLength(words))
                            hint("Rescue files without installing a vault, even if these words are already in use.")
                        }
                    } else {
                        chooseBackup
                    }
                } else if saving {
                    PageTitle(text: "save a backup.")
                    Illustration(name: "saved", height: 116).padding(.vertical, 24)
                    if case .backup(let library) = session.route {
                        saveSummary(library)
                    }
                    entry
                    hint("Keep your words separate from the backup. Save locally or on a drive to avoid cloud sync.")
                    Spacer(minLength: 24)
                    Button("Save encrypted file") {
                        editing = false
                        session.backUp(words: words)
                        words = ""
                    }
                    .buttonStyle(VaultActionStyle())
                    .accessibilityIdentifier("backup.files")
                    .disabled(!RecoveryWords.validLength(words) || file != nil)
                } else {
                    options
                }
            }
            .id(restoring ? "restore" : testing ? "test" : saving ? "save" : "options")
        }
        .onDisappear { words = "" }
        .onChange(of: file?.id) { _, id in exporting = id != nil }
        .fileExporter(isPresented: $exporting, item: file, contentTypes: [.vaultBackup]) { result in
            if let file { session.finishFileExport(file.id, result: result) }
            if case .success = result { saving = false }
        } onCancellation: {
            if let file { session.finishFileExport(file.id, result: nil) }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.vaultBackup],
                      allowsMultipleSelection: false) { result in
            if let request { session.finishImport(request, result: result) }
            request = nil
        } onCancellation: {
            if let request { session.finishImport(request, result: nil) }
            request = nil
        }
    }

    private func back() {
        editing = false
        words = ""
        if restoring { session.cancelSetup() }
        else if saving { saving = false }
        else if session.selectedFile != nil { session.clearBackupSelection() }
        else { session.closeBackup() }
    }

    @ViewBuilder private var options: some View {
        PageTitle(text: "backup & restore.")
        Illustration(name: "saved", height: 140).padding(.top, 20)
        settingsSection("This vault")
        settingsGroup {
            settingsLink("archive", "Save a backup", "Create an encrypted copy in Files") {
                saving = true
            }
        }
        settingsSection("Saved backups")
        settingsGroup {
            settingsLink("magnifying-glass", "Test a backup", "Verify a copy without changing this vault", action: chooseFile)
                .accessibilityIdentifier("backup.test")
            Divider().padding(.leading, 54)
            settingsLink("clock-counter-clockwise", "Restore a backup", "Lock this vault and restore a separate one",
                         action: session.showRestore)
        }
    }

    private var entry: some View {
        RecoveryWordEntry(words: $words, editing: $editing, identifier: "backup.words")
            .padding(.top, 26)
    }

    private func saveSummary(_ library: SampleLibrary) -> some View {
        let count = library.samples.count
        let items = count == 1 ? "1 item" : "\(count.formatted()) items"
        let estimate = estimatedBytes.map { " · About " + fileSize(Int64($0)) } ?? ""
        return summary(icon: "archive", title: items + estimate,
                       detail: "Includes folders and favorites. Skips Trash.")
            .task {
                let bytes = try? await StreamingBackup.estimatedSize(catalog: library.catalog, lengths: library.lengths)
                guard !Task.isCancelled, library.isUnlocked else { return }
                estimatedBytes = bytes
            }
    }

    private func selectedBackup(_ source: BackupFile.Source) -> some View {
        let hidden: Bool
        if case .backup(let library) = session.route { hidden = library.hideFilenames }
        else { hidden = false }
        return summary(icon: "file", title: hidden ? "Selected backup" : source.name,
                       detail: fileSize(Int64(source.byteCount)), canChange: true)
    }

    private func fileSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func summary(icon: String, title: String, detail: String, canChange: Bool = false) -> some View {
        HStack(spacing: 12) {
            Image("icon-" + icon).resizable().frame(width: 24, height: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title).font(.dm(16, .semibold)).lineLimit(2).truncationMode(.middle)
                    .accessibilityIdentifier("backup.summary")
                Text(detail).font(.dm(13)).foregroundStyle(Color.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if canChange {
                Button("Change", action: chooseFile)
                    .buttonStyle(VaultTextActionStyle(size: 15))
                    .accessibilityLabel("Choose another file")
                    .accessibilityIdentifier("backup.files")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
    }

    @ViewBuilder private var chooseBackup: some View {
        Illustration(name: "file-search", height: 150).padding(.vertical, 32)
        Text("Choose a .vaultbackup file and enter its nine recovery words.")
            .font(.dm(17, .semibold)).frame(maxWidth: 320).multilineTextAlignment(.center)
        if restoring {
            hint("Already using those words here? Choose Open read-only after selecting the file. You can save items to a separate encrypted backup.")
        }
        hint("Vault restores a separate copy. Your existing vaults stay unchanged.")
        Spacer(minLength: 24)
        Button("Choose backup in Files", action: chooseFile)
            .buttonStyle(VaultActionStyle())
            .accessibilityIdentifier("backup.files")
    }

    private func chooseFile() {
        words = ""
        editing = false
        request = session.startImport()
        importing = request != nil
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.dm(14)).foregroundStyle(Color.secondaryInk)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 340).padding(.top, 16)
    }
}
