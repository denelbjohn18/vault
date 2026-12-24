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
        VaultPage {
            RoundButton(name: "Back", icon: "caret-left") {
                if restoring { session.cancelSetup() } else { session.closeBackup() }
            }.frame(maxWidth: .infinity, alignment: .leading)
            PageTitle(text: restoring ? "restore a backup." : "back up this vault.")
                .padding(.top, 20)
            Illustration(name: restoring ? "file-search" : "saved", height: 124)
                .padding(.vertical, 12)
            if restoring { restoreControls } else { saveControls }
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
        hint("Enter this vault’s nine words to encrypt a copy of its originals, folders and favorites. Keep your words separate from the backup.")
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
        Button("Restore a backup", action: session.showRestore)
            .font(.dm(14, .medium)).frame(minHeight: 44)
    }

    @ViewBuilder private var restoreControls: some View {
        if session.selectedFile != nil {
            hint("File selected. Enter the nine words used for this backup. Vault will check the files before you set a new pattern.")
            entry
            hint("This creates a separate vault. Existing vaults stay in place.")
            Spacer(minLength: 24)
            Button("Verify backup") {
                editing = false
                session.verifyBackup(words: words)
                words = ""
            }
            .buttonStyle(VaultActionStyle())
            .accessibilityIdentifier("backup.verify")
            .disabled(!RecoveryWords.validLength(words))
        } else {
            hint("Choose a .vaultbackup file in Files. You’ll need its nine recovery words. Existing vaults stay in place.")
            Spacer(minLength: 24)
        }
        Button(session.selectedFile == nil ? "Choose backup in Files" : "Choose another file") {
            words = ""
            request = session.startImport()
            importing = request != nil
        }
        .buttonStyle(VaultActionStyle(light: session.selectedFile != nil))
        .accessibilityIdentifier("backup.files")
        .padding(.top, 10)
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.dm(15)).foregroundStyle(Color.secondaryInk)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
