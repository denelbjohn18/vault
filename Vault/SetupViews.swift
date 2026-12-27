import SwiftUI

struct WelcomeView: View {
    let begin: () -> Void
    let back: (() -> Void)?
    let restore: () -> Void
    let open: (() -> Void)?
    @State private var notice: PrivacyNotice.Document?

    var body: some View {
        VaultPage(canvas: .setupCanvas) {
            if let back {
                RoundButton(name: "Back", icon: "caret-left", plain: true, action: back)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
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
            if let open {
                Button("Open vault", action: open).buttonStyle(VaultActionStyle(narrow: true))
                    .accessibilityIdentifier("welcome.open")
                Button("Create vault", action: begin).buttonStyle(VaultTextActionStyle(size: 15))
            } else {
                Button("Create vault", action: begin).buttonStyle(VaultActionStyle(narrow: true))
            }
            Button("Restore a backup", action: restore)
                .buttonStyle(VaultTextActionStyle(size: 15))
                .accessibilityIdentifier("welcome.restore")
                .padding(.top, 4)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    privacyLink
                    Circle().frame(width: 3, height: 3).accessibilityHidden(true)
                    termsLink
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(spacing: 0) {
                    privacyLink
                    termsLink
                }
            }
            .buttonStyle(VaultTextActionStyle(size: 12))
            .foregroundStyle(Color.secondaryInk)
            .padding(.top, 12)
        }
        .sheet(item: $notice) { PrivacyNotice(page: $0) }
    }

    private var privacyLink: some View {
        Button("Privacy and deletion") { notice = .privacy }
            .accessibilityIdentifier("welcome.privacy")
    }

    private var termsLink: some View {
        Button("Terms and conditions") { notice = .terms }
            .accessibilityIdentifier("welcome.terms")
    }
}

struct WordsView: View {
    let session: VaultSession

    var body: some View {
        VaultPage(canvas: .setupCanvas) {
            RoundButton(name: "Back", icon: "caret-left", action: session.retryDrawing)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 16)
            SetupPrompt(first: "Save your", emphasis: "recovery words.")
            Illustration(name: "recovery-words", height: 114).padding(.vertical, 12)
            Text("If you forget your pattern, you’ll need all nine words in this order.")
                .foregroundStyle(Color.secondaryInk)
                .frame(maxWidth: 266)
                .padding(.bottom, 22)
            RecoveryWordGrid(phrase: session.words)
            Button("Generate new words", action: session.regenerate)
                .buttonStyle(VaultTextActionStyle())
                .foregroundStyle(Color.secondaryInk)
                .padding(.top, 4)
            Spacer(minLength: 28)
            Button {
                if session.hasCopiedWords {
                    session.checkWords()
                } else {
                    session.copyWords()
                }
            } label: {
                if session.hasCopiedWords {
                    Text("Continue")
                } else {
                    Label("Copy words", systemImage: "doc.on.doc")
                }
            }
            .buttonStyle(VaultActionStyle())
            .accessibilityIdentifier("setup.copy")
            .accessibilityHint(session.hasCopiedWords
                ? "Opens recovery word verification."
                : "Copies the nine words to this device’s clipboard.")
        }
        .multilineTextAlignment(.center)
    }
}

private struct RecoveryWordGrid: View {
    let phrase: String

    var body: some View {
        let words = phrase.split(separator: " ")
        ViewThatFits(in: .horizontal) {
            grid(words, columns: 3)
            grid(words, columns: 2)
            grid(words, columns: 1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 22)
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
        .accessibilityRepresentation {
            Text(phrase).accessibilityIdentifier("setup.words")
        }
    }

    private func grid(_ words: [Substring], columns: Int) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 18) {
            ForEach(Array(stride(from: 0, to: words.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(start..<min(start + columns, words.count), id: \.self) { index in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(index + 1)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Color.secondaryInk)
                            Text(words[index]).font(.dm(16, .medium))
                        }
                    }
                }
            }
        }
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
            SetupPrompt(first: "Your vault stays", emphasis: "on this device.")
            Illustration(name: "privacy").padding(.top, 16)
            Spacer(minLength: 20)
            Text("Deleting the app removes its local vaults. After setup, go to Settings → Backup & restore to save a separate encrypted copy.")
                .font(.dm(15)).foregroundStyle(Color.secondaryInk)
                .multilineTextAlignment(.center).padding(.top, 14)
            Spacer(minLength: 24)
            Button("Continue", action: session.finish).buttonStyle(VaultActionStyle(narrow: true))
                .accessibilityIdentifier("setup.continue")
        }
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
            Button("Draw a pattern", action: retry).buttonStyle(VaultTextActionStyle())
        }
    }
}

struct RecoverView: View {
    let session: VaultSession
    var confirming = false
    @State private var phrase = ""
    @FocusState private var editing: Bool

    var body: some View {
        if session.changingPattern {
            VStack(spacing: 0) {
                VaultToolbar {
                    RoundButton(name: "Back to lock screen", icon: "caret-left", action: back)
                    Spacer()
                }
                .zIndex(1)
                VaultPage {
                    PageTitle(text: "change pattern.")
                    Illustration(name: "recovery-words", height: 150).padding(.vertical, 28)
                    RecoveryWordEntry(words: $phrase, editing: $editing, identifier: "words.entry")
                    Text("Your files and recovery words stay the same.")
                        .font(.dm(14)).foregroundStyle(Color.secondaryInk).padding(.top, 16)
                    Spacer(minLength: 32)
                    submitButton
                }
                .multilineTextAlignment(.center)
            }
            .onDisappear { phrase = "" }
        } else {
            recoveryPage
        }
    }

    private var recoveryPage: some View {
        VaultPage(canvas: .setupCanvas) {
            RoundButton(name: "Back", icon: "caret-left", action: back)
                .frame(maxWidth: .infinity, alignment: .leading)
            PageTitle(text: confirming ? "check your words." : "recover access.").padding(.vertical, 18)
            Illustration(name: "recovery-words")
            Text("Enter all nine words in order.")
                .foregroundStyle(Color.secondaryInk).padding(.bottom, 14)
            RecoveryWordEntry(words: $phrase, editing: $editing, identifier: "words.entry", labeled: false)
            Text(confirming ? "Check your saved copy before creating the vault." :
                    "Only a vault still on this device can be opened. Choosing a new pattern keeps its files.")
                .font(.dm(13)).foregroundStyle(Color.secondaryInk).padding(14)
            Spacer(minLength: 24)
            submitButton
            if !confirming {
                Button("Rescue files") {
                    editing = false
                    session.rescue(phrase)
                    phrase = ""
                }
                .buttonStyle(VaultTextActionStyle()).accessibilityIdentifier("recover.rescue")
                .disabled(!RecoveryWords.validLength(phrase))
                Text("Open a verified local copy read-only if the vault is damaged.")
                    .font(.dm(13)).foregroundStyle(Color.secondaryInk)
                Button("Restore a backup", action: session.showRestore)
                    .buttonStyle(VaultTextActionStyle()).accessibilityIdentifier("recover.restore")
            }
            Button(confirming ? "Review words" : "Return to lock screen", action: back)
                .buttonStyle(VaultTextActionStyle())
        }
        .multilineTextAlignment(.center)
    }

    private var submitButton: some View {
        Button(confirming ? "Confirm words" : "Set a new pattern", action: submit)
            .buttonStyle(VaultActionStyle())
            .accessibilityIdentifier("words.submit")
            .disabled(!RecoveryWords.validLength(phrase))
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

struct RecoveryWordEntry: View {
    @Binding var words: String
    let editing: FocusState<Bool>.Binding
    let identifier: String
    var labeled = true

    var body: some View {
        VStack(spacing: 10) {
            if labeled {
                HStack(alignment: .firstTextBaseline) {
                    Text("Recovery words").font(.dm(16, .semibold))
                    Spacer()
                    wordCount
                }
                .padding(.horizontal, 4)
            }
            SecureField(labeled ? "Enter all nine words in order" : "Nine recovery words", text: $words)
                .accessibilityIdentifier(identifier)
                .font(.dm(16)).textInputAutocapitalization(.never).autocorrectionDisabled()
                .multilineTextAlignment(.leading).padding(15)
                .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .focused(editing)
                .submitLabel(.done)
                .onSubmit { editing.wrappedValue = false }
            if !labeled { wordCount }
        }
    }

    private var wordCount: some View {
        Text("\(words.split(whereSeparator: \.isWhitespace).count) of 9 words")
            .font(.dm(13)).monospacedDigit().foregroundStyle(Color.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }
}
