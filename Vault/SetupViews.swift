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
    let session: DemoSession
    @State private var copied = false

    var body: some View {
        VaultPage(canvas: .setupCanvas) {
            RoundButton(name: "Back", icon: "caret-left", action: session.retryDrawing)
                .frame(maxWidth: .infinity, alignment: .leading)
            SetupPrompt(first: "Save your", emphasis: "recovery words.").padding(.top, 20)
            Illustration(name: "recovery-words", height: 85).padding(.top, 8)
            Text("Use these words if you forget your pattern.")
                .foregroundStyle(Color.secondaryInk).padding(.bottom, 14)
            Text(session.words).font(.dm(16))
                .padding(15)
                .frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .accessibilityIdentifier("setup.words")
            Button(copied ? "Copied" : "Copy all nine words") {
                UIPasteboard.general.setItems([["public.utf8-plain-text": session.words]],
                                               options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
                copied = true
            }
            .buttonStyle(VaultActionStyle(light: true))
            .padding(.top, 16)
            Button("Generate new words") {
                copied = false
                session.regenerate()
            }
            .font(.dm(14, .medium)).frame(minHeight: 44)
            Text("These nine words belong to this practice vault. Save them outside Vault to try recovery.")
                .font(.dm(13)).foregroundStyle(Color.secondaryInk).padding(14)
            Spacer(minLength: 20)
            Text("Demo only. All data resets when you quit the app.")
                .font(.dm(12)).foregroundStyle(Color.secondaryInk).padding(.bottom, 12)
            Button("I’ve saved my words", action: session.chooseStorage)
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
    let session: DemoSession

    var body: some View {
        VaultPage(canvas: .setupCanvas) {
            RoundButton(name: "Back", icon: "caret-left", action: session.reviewWords)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 20)
            SetupPrompt(first: "Where should we", emphasis: "keep your photos?")
            Illustration(name: session.backupPreview ? "backup-enabled" : "backup").padding(.top, 16)
            Spacer(minLength: 20)
            choice(UIDevice.current.userInterfaceIdiom == .pad ? "Only on this iPad" : "Only on this iPhone", false)
            choice("Also back up to iCloud", true).padding(.top, 8)
            Text(session.backupPreview ? "Preview only. Nothing is uploaded to iCloud." :
                    "Practice only. Nothing is saved after you quit.")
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
    let session: DemoSession
    @State private var phrase = ""

    var body: some View {
        VaultPage(canvas: .setupCanvas) {
            RoundButton(name: "Back", icon: "caret-left", action: session.lock)
                .frame(maxWidth: .infinity, alignment: .leading)
            PageTitle(text: "recover access.").padding(.vertical, 18)
            Illustration(name: "recovery-words")
            Text("Paste or type all nine recovery words.")
                .foregroundStyle(Color.secondaryInk).padding(.bottom, 14)
            TextField("Enter recovery key…", text: $phrase, axis: .vertical)
                .font(.dm(16)).textInputAutocapitalization(.never).autocorrectionDisabled()
                .multilineTextAlignment(.leading).padding(15)
                .frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
            Text("Use only practice words from this session. They cannot restore missing files.")
                .font(.dm(13)).foregroundStyle(Color.secondaryInk).padding(14)
            Spacer(minLength: 24)
            Button("Set a new pattern") { session.recover(phrase) }
                .buttonStyle(VaultActionStyle())
                .disabled(phrase.split(whereSeparator: \.isWhitespace).count != 9)
            Button("Return to lock screen", action: session.lock).font(.dm(14, .medium)).frame(minHeight: 44)
        }
        .multilineTextAlignment(.center)
    }
}
