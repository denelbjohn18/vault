import SwiftUI

@main
struct VaultApp: App {
    init() { TransferFolder.cleanAfterRelaunch() }

    @State private var session = VaultSession.live()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            VaultRoot(session: session)
                .font(.dm(15))
                .foregroundStyle(Color.ink)
                .tint(Color.ink)
                .buttonStyle(.plain)
                .background(PrivacyCover(inactive: phase != .active))
                .task { session.start() }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
                    session.lock()
                }
                .onChange(of: phase) { _, newPhase in
                    if newPhase == .background { session.lock() }
                }
        }
    }
}

// Cover the entire app window, including sheets presented above the root view.
private struct PrivacyCover: UIViewRepresentable {
    let inactive: Bool

    func makeUIView(context: Context) -> UIView { UIView() }

    func makeCoordinator() -> UIView {
        let cover = UIView()
        cover.backgroundColor = UIColor(Color.setupCanvas)
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cover.accessibilityViewIsModal = true
        return cover
    }

    func updateUIView(_ anchor: UIView, context: Context) {
        let cover = context.coordinator
        guard inactive, let window = anchor.window else {
            cover.removeFromSuperview()
            return
        }
        cover.frame = window.bounds
        window.addSubview(cover)
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: UIView) {
        coordinator.removeFromSuperview()
    }
}

private struct VaultRoot: View {
    let session: VaultSession

    var body: some View {
        screen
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
        case .welcome:
            WelcomeView(begin: session.begin, unlock: session.lock, restore: session.showRestore)
        case .draw:
            PatternView(mode: .create, hideTrail: session.hideTrail, back: session.cancelSetup,
                        submit: session.propose, recover: session.showRecovery)
        case .confirm:
            PatternView(mode: .confirm(session.pendingPattern), hideTrail: session.hideTrail, back: session.retryDrawing,
                        submit: session.confirm, recover: session.showRecovery)
        case .words:
            WordsView(session: session)
        case .verifyWords:
            RecoverView(session: session, confirming: true)
        case .storage:
            StorageView(session: session)
        case .library(let library, let isNew):
            LibraryRoot(library: library, session: session, firstVisit: isNew)
        case .unlock:
            PatternView(mode: .unlock, hideTrail: session.hideTrail, back: session.welcome,
                        submit: session.unlock, recover: session.showRecovery, create: session.begin,
                        openInvitation: { session.notice = "Invitations aren’t connected in this offline build." })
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
