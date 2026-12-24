import SwiftUI

struct WelcomeView: View {
    let begin: () -> Void
    let unlock: () -> Void

    var body: some View {
        VaultPage(canvas: .setupCanvas) {
            RoundButton(name: "Close", icon: "x", plain: true, action: unlock)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Spacer(minLength: 22)
            Text("vault.")
                .font(.custom("PlusJakartaSans-ExtraBold", size: 33, relativeTo: .title))
                .accessibilityAddTraits(.isHeader)
            Text("Secure your files\nwith a pattern.")
                .font(.prompt()).tracking(-1).lineSpacing(2)
                .multilineTextAlignment(.center)
                .padding(.top, 16)
            Illustration(name: "welcome", height: 327).padding(.top, 22)
            Spacer(minLength: 16)
            Button("Begin", action: begin).buttonStyle(VaultActionStyle(narrow: true))
            Button("I have a vault", action: unlock).font(.dm(14, .medium)).frame(minHeight: 44)
        }
    }
}

struct WordsView: View {
    let session: VaultSession
    @State private var copied: UUID?

    var body: some View {
        VaultPage(canvas: .setupCanvas) {
            RoundButton(name: "Back", icon: "caret-left", action: session.retryDrawing)
                .frame(maxWidth: .infinity, alignment: .leading)
            SetupPrompt(first: "Save your", emphasis: "recovery words.").padding(.top, 20)
            Illustration(name: "recovery-words", height: 85).padding(.top, 8)
            Text("Use these words if you forget your pattern.")
                .foregroundStyle(Color.secondaryInk).padding(.bottom, 14)
            VStack(alignment: .leading, spacing: 4) {
                Text(session.words).font(.dm(16))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("setup.words")
                Button {
                    copied = session.copyWords() ? UUID() : nil
                } label: {
                    Label(copied == nil ? "Copy words" : "Copied",
                          systemImage: copied == nil ? "doc.on.doc" : "checkmark")
                        .font(.dm(14, .medium)).frame(minHeight: 44)
                }
                .accessibilityIdentifier("setup.copy")
                .accessibilityHint("Copies all nine words on this device for one minute.")
                .task(id: copied) {
                    guard copied != nil else { return }
                    do { try await Task.sleep(for: .seconds(3)) } catch { return }
                    copied = nil
                }
                Text("On this device for 1 minute. Paste only into a trusted app.")
                    .font(.dm(13)).foregroundStyle(Color.secondaryInk)
                    .multilineTextAlignment(.leading)
            }
            .padding(15)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
            Button("Generate new words") {
                copied = nil
                session.regenerate()
            }
            .font(.dm(14, .medium)).frame(minHeight: 44)
            Text("Save all nine words in order, separately from your device. Finish setup before switching apps. You won’t see these words again.")
                .font(.dm(14)).foregroundStyle(Color.secondaryInk).padding(12)
            Spacer(minLength: 20)
            Text("If you lose both the pattern and the words, you’ll lose access. These words cannot restore deleted files.")
                .font(.dm(13)).foregroundStyle(Color.secondaryInk).padding(.bottom, 12)
            Button("I’ve saved my words", action: session.checkWords)
                .buttonStyle(VaultActionStyle()).accessibilityIdentifier("setup.saved")
        }
        .multilineTextAlignment(.center)
    }
}

private struct SetupPrompt: View {
    let first: String
    let emphasis: String

    var body: some View {
        VStack(spacing: 0) {
            Text(first).font(.prompt())
            Text(emphasis).font(.prompt(true))
        }
        .tracking(-1).multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct StorageView: View {
    let session: VaultSession

    var body: some View {
        VaultPage(canvas: .setupCanvas) {
            RoundButton(name: "Back", icon: "caret-left", action: session.reviewWords)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 20)
            SetupPrompt(first: "Where should we", emphasis: "keep your photos?")
            Illustration(name: session.backupPreview ? "backup-enabled" : "backup").padding(.top, 16)
            Spacer(minLength: 20)
            choice(UIDevice.current.userInterfaceIdiom == .pad ? "Only on this iPad" : "Only on this iPhone", false)
            choice("Preview iCloud backup", true).padding(.top, 8)
            Text(session.backupPreview ? "Preview only. Your vault stays on this device. No backup is created." :
                    "Only on this device. Deleting the app removes your vaults.")
                .font(.dm(13)).foregroundStyle(Color.secondaryInk)
                .multilineTextAlignment(.center).padding(.top, 14)
            Spacer(minLength: 24)
            Button("Continue", action: session.finish).buttonStyle(VaultActionStyle(narrow: true))
                .accessibilityIdentifier("setup.continue")
        }
    }

    private func choice(_ label: String, _ value: Bool) -> some View {
        let selected = session.backupPreview == value
        return Button { session.backupPreview = value } label: {
            Text(label).font(.dm(15, .medium))
                .padding(12).frame(maxWidth: 271, minHeight: 63)
                .foregroundStyle(selected ? Color.white : .ink)
                .background(selected ? Color.black : .white, in: Capsule())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct UnknownPatternView: View {
    let retry: () -> Void
    let create: () -> Void

    var body: some View {
        VaultPage {
            RoundButton(name: "Lock", icon: "lock-simple", action: retry)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Spacer(minLength: 20)
            Illustration(name: "file-search", height: 178)
            Text("no files yet.").font(.dm(33, .heavy)).tracking(-0.95).padding(.top, 16)
            Spacer(minLength: 20)
            Button("Create a vault", action: create).buttonStyle(VaultActionStyle())
            Button("Draw a pattern", action: retry).font(.dm(14, .medium)).frame(minHeight: 44)
        }
    }
}

struct RecoverView: View {
    let session: VaultSession
    var confirming = false
    @State private var phrase = ""
    @FocusState private var editing: Bool

    var body: some View {
        VaultPage(canvas: .setupCanvas) {
            RoundButton(name: "Back", icon: "caret-left", action: back)
                .frame(maxWidth: .infinity, alignment: .leading)
            PageTitle(text: confirming ? "check your words." : "recover access.").padding(.vertical, 18)
            Illustration(name: "recovery-words")
            Text("Enter all nine words in order.")
                .foregroundStyle(Color.secondaryInk).padding(.bottom, 14)
            SecureField("Nine recovery words", text: $phrase)
                .accessibilityIdentifier("words.entry")
                .font(.dm(16)).textInputAutocapitalization(.never).autocorrectionDisabled()
                .multilineTextAlignment(.leading).padding(15)
                .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .focused($editing)
                .submitLabel(.done)
                .onSubmit { editing = false }
            Text("\(phrase.split(whereSeparator: \.isWhitespace).count) of 9 words")
                .font(.dm(13)).foregroundStyle(Color.secondaryInk).padding(.top, 10)
            Text(confirming ? "Check your saved copy before creating the vault." :
                    "Only a vault still on this device can be opened. Choosing a new pattern keeps its files.")
                .font(.dm(13)).foregroundStyle(Color.secondaryInk).padding(14)
            Spacer(minLength: 24)
            Button(confirming ? "Confirm words" : "Set a new pattern", action: submit)
                .buttonStyle(VaultActionStyle())
                .accessibilityIdentifier("words.submit")
                .disabled(!RecoveryWords.validLength(phrase))
            Button(confirming ? "Review words" : "Return to lock screen", action: back)
                .font(.dm(14, .medium)).frame(minHeight: 44)
        }
        .multilineTextAlignment(.center)
    }

    private func back() {
        if confirming { session.reviewWords() } else { session.lock() }
    }

    private func submit() {
        guard RecoveryWords.validLength(phrase) else { return }
        editing = false
        if confirming { session.verify(phrase) } else { session.recover(phrase) }
        phrase = ""
    }
}
