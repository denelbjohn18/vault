import UIKit
import UniformTypeIdentifiers
import Observation

@MainActor @Observable
final class VaultSession {
    enum Route {
        case startup, welcome, unlock, unknown, recover
        case draw, confirm, words, verifyWords, storage
        case library(SampleLibrary, isNew: Bool)
    }

    private let store: OfflineStore
    private let delay: RecoveryDelay
    private var generation = UUID()
    private var hasExistingVault = false
    private var recovery: String?
    private var copiedChange: Int?
    private let pasteboard: UIPasteboard
    private(set) var pendingPattern: [Int] = []
    private(set) var words = ""
    private(set) var route: Route = .startup
    private(set) var operation: Task<Void, Never>?
    var backupPreview = false
    var hideTrail: Bool {
        didSet { delay.defaults.set(hideTrail, forKey: "access.hideTrail") }
    }
    var notice: String?

    init(store: OfflineStore = OfflineStore(), defaults: UserDefaults = .standard,
         pasteboard: UIPasteboard = .general) {
        self.pasteboard = pasteboard
        self.store = store
        self.delay = RecoveryDelay(defaults: defaults)
        hideTrail = defaults.bool(forKey: "access.hideTrail")
    }

    static func live() -> VaultSession {
        #if DEBUG && targetEnvironment(simulator)
        // Each UI test gets its own store, even when a developer has a vault on this simulator.
        if let value = ProcessInfo.processInfo.environment["VAULT_UI_TEST_ID"],
           let id = UUID(uuidString: value) {
            let name = "VaultUITests." + id.uuidString
            return VaultSession(store: OfflineStore(root: URL.temporaryDirectory.appending(path: name),
                                                     service: name),
                                defaults: UserDefaults(suiteName: name) ?? .standard)
        }
        #endif
        return VaultSession()
    }

    func start() {
        guard case .startup = route else { return }
        run {
            let existing = try await self.store.hasVaults()
            try Task.checkCancellation()
            self.hasExistingVault = existing
            self.route = existing ? .unlock : .welcome
        }
    }

    func lock() {
        operation?.cancel()
        operation = nil
        generation = UUID()
        discardObsoleteCopy()
        store.lock()
        if case .library(let library, _) = route { library.clear() }
        recovery = nil
        pendingPattern = []
        words = ""
        notice = nil
        backupPreview = false
        route = .unlock
    }

    func welcome() {
        lock()
        route = .welcome
    }

    func begin() {
        lock()
        route = .draw
    }

    func unlock(_ pattern: [Int]) {
        run {
            do {
                let opened = try await self.store.unlock(pattern: pattern)
                try self.present(opened)
            } catch StoreError.noMatch {
                try Task.checkCancellation()
                self.pendingPattern = pattern
                self.route = .unknown
            }
        }
    }

    func createFromAttempt() {
        if PatternRule.strict.accepts(pendingPattern) {
            route = .confirm
        } else {
            begin()
        }
    }

    func retryDrawing() {
        discardObsoleteCopy()
        pendingPattern = []
        words = ""
        route = .draw
    }

    func propose(_ pattern: [Int]) {
        pendingPattern = pattern
        route = .confirm
    }

    func confirm(_ pattern: [Int]) {
        guard case .confirm = route, pendingPattern == pattern else { return }
        if let recovery {
            run {
                let opened = try await self.store.recover(words: recovery, newPattern: pattern)
                try self.present(opened)
            }
        } else {
            regenerate()
            if !words.isEmpty { route = .words }
        }
    }

    @discardableResult
    func copyWords() -> Bool {
        guard case .words = route, RecoveryWords.validLength(words) else { return false }
        let before = pasteboard.changeCount
        pasteboard.setItems([[UTType.utf8PlainText.identifier: words]],
                            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)])
        let after = pasteboard.changeCount
        guard after != before else {
            notice = "Couldn’t copy your recovery words. Write them down in order."
            return false
        }
        copiedChange = after
        return true
    }

    private func discardObsoleteCopy() {
        guard let copiedChange else { return }
        self.copiedChange = nil
        if pasteboard.changeCount == copiedChange {
            pasteboard.setItems([], options: [.localOnly: true])
        }
    }

    func regenerate() {
        do {
            words = try RecoveryWords.generate()
            discardObsoleteCopy()
        }
        catch { notice = "Couldn’t generate new words. Try again before continuing." }
    }

    func reviewWords() { route = .words }
    func checkWords() { route = .verifyWords }

    func verify(_ input: String) {
        guard case .verifyWords = route, !words.isEmpty,
              RecoveryWords.validLength(input), VaultCrypto.normalize(input) == words else {
            notice = "The nine words don’t match. Check the order and try again."
            return
        }
        route = .storage
    }

    func finish() {
        guard case .storage = route, !pendingPattern.isEmpty, !words.isEmpty else { return }
        run {
            let catalog = LibraryCatalog(backupPreview: self.backupPreview)
            let bytes = try PropertyListEncoder().encode(catalog)
            let opened = try await self.store.create(pattern: self.pendingPattern, words: self.words,
                                                     catalog: bytes)
            try self.present(opened, isNew: true)
        }
    }

    func showRecovery() {
        lock()
        route = .recover
    }

    func recover(_ input: String) {
        guard case .recover = route, RecoveryWords.validLength(input) else { return }
        let wait = delay.remaining()
        guard wait == 0 else {
            notice = "Please wait \(wait) seconds before trying again."
            return
        }
        run {
            do {
                try await self.store.verifyRecovery(words: input)
                try Task.checkCancellation()
                self.delay.reset()
                self.recovery = input
                self.route = .draw
            } catch StoreError.noMatch {
                try Task.checkCancellation()
                self.delay.failed()
                self.notice = "These words couldn’t open a local vault. Check the words and order."
            }
        }
    }

    func cancelDrawing() {
        if recovery != nil || hasExistingVault { lock() } else { welcome() }
    }

    private func present(_ opened: OpenedVault, isNew: Bool = false) throws {
        try Task.checkCancellation()
        guard store.isCurrent(opened.handle) else { throw StoreError.locked }
        let library = try SampleLibrary(store: store, opened: opened)
        hasExistingVault = true
        copiedChange = nil  // Allow pasting after setup. iOS expires the item independently.
        recovery = nil
        pendingPattern = []
        words = ""
        backupPreview = false
        route = .library(library, isNew: isNew)
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        guard operation == nil else { return }
        let token = generation
        operation = Task {
            defer { if generation == token { operation = nil } }
            do {
                try Task.checkCancellation()
                try await work()
            } catch {
                guard token == generation, !Task.isCancelled else { return }
                store.lock()
                if case .startup = route { route = .unlock }
                switch error {
                case StoreError.duplicatePattern:
                    retryDrawing()
                    notice = "Choose a different pattern. No changes were saved."
                case StoreError.duplicateWords:
                    regenerate()
                    route = .words
                    notice = "Save the new set of words and confirm them again."
                case StoreError.missingSalt:
                    notice = "Device access is missing. Choose Recover and use your nine words."
                case StoreError.corrupt, is DecodingError:
                    notice = "Local data could not be verified. Keep the existing files intact."
                default:
                    notice = "Vault couldn’t complete this step. Unlock the device, check free space and try again."
                }
            }
        }
    }
}
