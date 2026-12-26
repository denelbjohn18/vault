import SwiftUI
import UniformTypeIdentifiers

struct BackupView: View {
    let session: VaultSession
    let restoring: Bool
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
                RoundButton(name: "Back", icon: "caret-left") {
                    if restoring { session.cancelSetup() } else { session.closeBackup() }
                }
                Spacer()
                if !restoring {
                    RoundButton(name: "Lock now", icon: "lock-simple", action: session.lock)
                }
            }
            VaultPage {
                PageTitle(text: restoring ? "restore a backup." : testing ? "test a backup." : "back up this vault.")
                Illustration(name: restoring || testing ? "file-search" : "saved", height: 124)
                    .padding(.vertical, 12)
                if restoring || testing { restoreControls } else { saveControls }
            }
        }
        .onDisappear { words = "" }
        .onChange(of: file?.id) { _, id in exporting = id != nil }
        .fileExporter(isPresented: $exporting, item: file, contentTypes: [.vaultBackup]) { result in
            if let file { session.finishFileExport(file.id, result: result) }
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

    @ViewBuilder private var entry: some View {
        SecureField("Nine recovery words", text: $words)
            .accessibilityIdentifier("backup.words")
            .font(.dm(16)).textInputAutocapitalization(.never).autocorrectionDisabled()
            .focused($editing).submitLabel(.done).onSubmit { editing = false }
            .padding(16).frame(minHeight: 60)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
            .padding(.top, 14)
        Text("\(words.split(whereSeparator: \.isWhitespace).count) of 9 words")
            .font(.dm(13)).foregroundStyle(Color.secondaryInk).padding(.bottom, 14)
    }

    @ViewBuilder private var saveControls: some View {
        hint("Enter this vault’s nine words to encrypt a copy of its originals, folders and favorites. Trash is excluded. Keep your words separate from the backup.")
        entry
        hint("Choose On My iPhone, On My iPad or an external drive to stay offline. Other Files locations may sync. Allow space for another copy of all originals.")
        Spacer(minLength: 24)
        Button("Save encrypted file") {
            editing = false
            session.backUp(words: words)
            words = ""
        }
        .buttonStyle(VaultActionStyle())
        .accessibilityIdentifier("backup.files")
        .disabled(!RecoveryWords.validLength(words) || session.preparedFile != nil)
        Button("Test a backup") { chooseFile() }
            .buttonStyle(VaultTextActionStyle())
            .accessibilityHint("Verify a backup from Files without changing this vault.")
            .accessibilityIdentifier("backup.test")
        Button("Restore a backup", action: session.showRestore)
            .buttonStyle(VaultTextActionStyle())
    }

    @ViewBuilder private var restoreControls: some View {
        if session.selectedFile != nil {
            hint(restoring
                 ? "File selected. Enter the nine words used for this backup. Vault will check the files before you set a new pattern."
                 : "Use the nine words for the selected backup. Vault will check every file and restore one in encrypted temporary storage.")
            entry
            hint(restoring
                 ? "This creates a separate vault. Existing vaults stay in place."
                 : "The test copy is discarded. Your vault and the backup stay unchanged.")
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
        } else {
            hint("Choose a .vaultbackup file in Files. You’ll need its nine recovery words. Existing vaults stay in place.")
            Spacer(minLength: 24)
        }
        Button(session.selectedFile == nil ? "Choose backup in Files" : "Choose another file") {
            chooseFile()
        }
        .buttonStyle(VaultActionStyle(light: session.selectedFile != nil))
        .accessibilityIdentifier("backup.files")
        .padding(.top, 10)
    }

    private func chooseFile() {
        words = ""
        editing = false
        request = session.startImport()
        importing = request != nil
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.dm(15)).foregroundStyle(Color.secondaryInk)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
