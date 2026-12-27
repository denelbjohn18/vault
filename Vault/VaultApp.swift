import SwiftUI

@main
struct VaultApp: App {
    init() { TransferFolder.cleanAfterRelaunch() }

    @State private var session = VaultSession.live()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            VaultRoot(session: session)
                .environment(session)
                .font(.dm(15))
                .foregroundStyle(Color.ink)
                .tint(Color.ink)
                .buttonStyle(.plain)
                .background(PrivacyCover(inactive: phase != .active || session.wordsReturnBy != nil,
                                         session: session))
                .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidChangeNotification)) { _ in
                    session.activity()
                }
                .task { session.start() }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                    switch session.route {
                    case .library(let library, _), .backup(let library): library.clearThumbnails()
                    default: break
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
                    session.lock()
                }
                .onChange(of: phase) { _, newPhase in
                    if newPhase == .background {
                        session.enterBackground()
                    } else if newPhase == .active {
                        if UIApplication.shared.isProtectedDataAvailable { session.becomeActive() }
                        else { session.lock() }
                    }
                }
        }
    }
}

// Cover the entire app window, including sheets presented above the root view.
private struct PrivacyCover: UIViewRepresentable {
    let inactive: Bool
    let session: VaultSession

    // Observe input on the window so presented sheets also count. Never consume or log events.
    final class Anchor: UIView, UIGestureRecognizerDelegate {
        weak var session: VaultSession?
        private let input = UITapGestureRecognizer()
        private let cover = UIView()
        var inactive = false { didSet { updateCover() } }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            // The presenting view can detach while a full-screen sheet still owns the window.
            if let window, input.view !== window {
                input.view?.removeGestureRecognizer(input)
                input.delegate = self
                window.addGestureRecognizer(input)
            }
            updateCover()
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            session?.activity()
            return false
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
            session?.activity()
            return false
        }

        func detach() {
            input.view?.removeGestureRecognizer(input)
            cover.removeFromSuperview()
        }

        private func updateCover() {
            guard inactive, let window = window ?? input.view as? UIWindow else {
                cover.removeFromSuperview()
                return
            }
            cover.backgroundColor = UIColor(Color.setupCanvas)
            cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            cover.accessibilityViewIsModal = true
            cover.frame = window.bounds
            window.addSubview(cover)
        }
    }

    func makeUIView(context: Context) -> Anchor { Anchor() }

    static func dismantleUIView(_ anchor: Anchor, coordinator: ()) { anchor.detach() }

    func updateUIView(_ anchor: Anchor, context: Context) {
        anchor.session = session
        anchor.inactive = inactive
    }
}

private struct VaultRoot: View {
    let session: VaultSession
    @Environment(\.isSceneCaptured) private var captured

    var body: some View {
        Group {
            if captured {
                ContentUnavailableView("Vault is locked", systemImage: "lock.fill",
                                       description: Text("Stop screen recording or mirroring to continue."))
            } else {
                screen
            }
        }
        .onChange(of: captured, initial: true) { _, active in
            if active { session.lock() }
        }
        .disabled(session.operation != nil)
        .overlay {
            if session.operation != nil {
                VStack(spacing: 12) {
                    ProgressView(session.transferStatus ?? "Working…")
                    if session.transferStatus != nil {
                        Button("Cancel and lock", action: session.lock).frame(minHeight: 44)
                    }
                }
                .padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            }
        }
        .alert("Vault", isPresented: Binding(
            get: { session.notice != nil },
            set: { if !$0 { session.notice = nil } }
        )) {
            Button("OK") { session.notice = nil }
        } message: {
            Text(session.notice ?? "")
        }
    }

    @ViewBuilder private var screen: some View {
        switch session.route {
        case .startup:
            Color.setupCanvas.ignoresSafeArea()
        case .welcome(let fromUnlock):
            let back: (() -> Void)? = fromUnlock ? { session.lock() } : nil
            let open: (() -> Void)? = session.hasExistingVault ? { session.lock() } : nil
            WelcomeView(begin: session.begin, back: back, restore: session.showRestore, open: open)
        case .draw:
            PatternView(mode: .create, hideTrail: session.hideTrail, back: session.cancelSetup,
                        submit: session.propose, recover: session.showRecovery)
        case .confirm:
            PatternView(mode: .confirm(session.pendingPattern), hideTrail: session.hideTrail, back: session.retryDrawing,
                        submit: session.confirm, recover: session.showRecovery)
        case .words:
            if session.wordsReturnBy == nil {
                WordsView(session: session)
            } else {
                Color.setupCanvas.ignoresSafeArea()
            }
        case .verifyWords:
            RecoverView(session: session, confirming: true)
        case .storage:
            StorageView(session: session)
        case .library(let library, let isNew):
            if library.isRescue {
                RescueView(library: library, session: session)
            } else {
                LibraryRoot(library: library, session: session, firstVisit: isNew)
            }
        case .unlock:
            PatternView(mode: .unlock, hideTrail: session.hideTrail, back: { session.welcome(fromUnlock: true) },
                        submit: session.unlock, recover: session.showRecovery, create: session.begin,
                        idleLimit: session.idleLimit)
        case .unknown:
            UnknownPatternView(retry: session.lock, create: session.createFromAttempt)
        case .backup:
            BackupView(session: session, restoring: false)
        case .restore:
            BackupView(session: session, restoring: true)
        case .recover:
            RecoverView(session: session)
        }
    }
}
