import UIKit
import UniformTypeIdentifiers
import Observation

@MainActor @Observable
final class VaultSession {
    enum Route {
        case startup, welcome(fromUnlock: Bool), unlock, unknown, recover
        case draw, confirm, words, verifyWords, storage
        case library(SampleLibrary, isNew: Bool)
        case backup(SampleLibrary), restore
    }

    private let store: OfflineStore
    private let delay: RecoveryDelay
    private var fileRequest: UUID?
    private(set) var selectedFile: BackupFile?
    private(set) var preparedFile: BackupFile?
    private(set) var transferStatus: String?
    private var generation = UUID()
    private(set) var hasExistingVault = false
    var libraryTab: LibraryTab = .files
    private var patternChangeVault: UUID?
    var changingPattern: Bool { patternChangeVault != nil }
    private var recovery: String?
    private var copiedChange: Int?
    var hasCopiedWords: Bool { copiedChange != nil }
    private let pasteboard: UIPasteboard
    private(set) var pendingPattern: [Int] = []
    private(set) var words = ""
    private(set) var route: Route = .startup {
        didSet {
            wordsReturnBy = nil
            scheduleLock()
        }
    }
    enum IdleLimit: Int, CaseIterable {
        case one = 1, two = 2, five = 5
        var duration: Duration { .seconds(60 * rawValue) }
    }
    var idleLimit: IdleLimit {
        didSet {
            delay.defaults.set(idleLimit.rawValue, forKey: "access.idleMinutes")
            scheduleLock()
        }
    }
    @ObservationIgnored private var idleTask: Task<Void, Never>?
    @ObservationIgnored private(set) var idleDeadline: ContinuousClock.Instant?
    private(set) var wordsReturnBy: ContinuousClock.Instant?
    private static let wordsLifetime = 60
    @ObservationIgnored private var recording = false
    private(set) var operation: Task<Void, Never>?
    var hideTrail: Bool {
        didSet { delay.defaults.set(hideTrail, forKey: "access.hideTrail") }
    }
    var notice: String?

    init(store: OfflineStore = OfflineStore(), defaults: UserDefaults = .standard,
         pasteboard: UIPasteboard = .general) {
        self.pasteboard = pasteboard
        self.store = store
        self.delay = RecoveryDelay(defaults: defaults)
        idleLimit = IdleLimit(rawValue: defaults.integer(forKey: "access.idleMinutes")) ?? .two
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
            self.route = existing ? .unlock : .welcome(fromUnlock: false)
        }
    }

    func activity(at time: ContinuousClock.Instant = .now) {
        guard wordsReturnBy == nil, let deadline = idleDeadline else { return }
        if time >= deadline { lock() }
        else { scheduleLock(at: time) }
    }

    func enterBackground(at time: ContinuousClock.Instant = .now) {
        // Only uncommitted creation can pause. Never retain access to a vault.
        guard case .words = route, recovery == nil, selectedFile == nil, operation == nil,
              !pendingPattern.isEmpty, RecoveryWords.validLength(words), let idleDeadline else {
            lock()
            return
        }
        store.lock()
        let limit = wordsReturnBy ?? time.advanced(by: .seconds(Self.wordsLifetime))
        wordsReturnBy = min(limit, idleDeadline)
        armTimer()
    }

    func becomeActive(at time: ContinuousClock.Instant = .now) {
        guard let deadline = wordsReturnBy else { return }
        // The process may have been suspended before the timer got to run.
        guard time < deadline else { cancelSetup(); return }
        wordsReturnBy = nil
        armTimer()
    }

    func recordingChanged(_ active: Bool) {
        guard case .library(let library, _) = route, library.isUnlocked, recording != active else { return }
        recording = active
        scheduleLock()
    }

    private func scheduleLock(at time: ContinuousClock.Instant = .now) {
        switch route {
        case .welcome, .unlock, .startup: idleDeadline = nil
        case .library where recording: idleDeadline = nil
        default: idleDeadline = time.advanced(by: idleLimit.duration)
        }
        armTimer()
    }

    private func armTimer() {
        idleTask?.cancel()
        idleTask = nil
        guard let deadline = wordsReturnBy ?? idleDeadline else { return }
        idleTask = Task { [weak self] in
            do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
            guard !Task.isCancelled, let self else { return }
            if self.wordsReturnBy != nil { self.cancelSetup() }
            else { self.lock() }
        }
    }

    func lock() {
        recording = false
        operation?.cancel()
        operation = nil
        generation = UUID()
        discardObsoleteCopy()
        store.lock()
        switch route {
        case .library(let library, _), .backup(let library): library.clear()
        default: break
        }
        fileRequest = nil
        selectedFile = nil
        preparedFile = nil
        transferStatus = nil
        patternChangeVault = nil
        libraryTab = .files
        recovery = nil
        pendingPattern = []
        words = ""
        notice = nil
        route = .unlock
    }

    func welcome(fromUnlock: Bool = false) {
        lock()
        route = .welcome(fromUnlock: fromUnlock)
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
                let opened: OpenedVault
                if let file = self.selectedFile {
                    self.transferStatus = "Verifying and restoring…"
                    opened = try await self.store.restore(file, words: recovery, newPattern: pattern)
                } else {
                    opened = try await self.store.recover(words: recovery, newPattern: pattern,
                                                          vaultID: self.patternChangeVault)
                }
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
                            options: [.localOnly: true,
                                      .expirationDate: Date().addingTimeInterval(TimeInterval(Self.wordsLifetime))])
        let after = pasteboard.changeCount
        guard after != before else {
            notice = "Couldn’t copy your recovery words. Tap Copy words to try again."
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
            let catalog = LibraryCatalog()
            let bytes = try PropertyListEncoder().encode(catalog)
            let opened = try await self.store.create(pattern: self.pendingPattern, words: self.words,
                                                     catalog: bytes)
            try self.present(opened, isNew: true)
        }
    }

    func showBackup() {
        guard case .library(let library, _) = route, !library.fromArchive, !library.saving, library.isUnlocked else { return }
        route = .backup(library)
    }

    func clearBackupSelection() {
        guard case .backup = route, operation == nil else { return }
        selectedFile = nil
        fileRequest = nil
    }

    func closeBackup() {
        guard case .backup(let library) = route, operation == nil else { return }
        preparedFile = nil
        clearBackupSelection()
        route = .library(library, isNew: false)
    }

    func backUp(words: String) {
        guard case .backup(let library) = route, selectedFile == nil, fileRequest == nil,
              preparedFile == nil, canAttempt(words) else { return }
        run {
            self.transferStatus = "Encrypting and verifying…"
            let file = try await library.makeBackup(words: words)
            try Task.checkCancellation()
            self.delay.reset()
            self.preparedFile = file
        }
    }

    func cancelRescueCopy() {
        guard case .library(let library, _) = route, library.fromArchive,
              operation == nil, preparedFile == nil else { return }
        words = ""
    }

    func saveRescueCopy(_ selection: Set<Int>, confirmation: String) {
        guard case .library(let library, _) = route, library.fromArchive, library.isUnlocked,
              !selection.isEmpty, preparedFile == nil, RecoveryWords.validLength(words) else { return }
        guard VaultCrypto.normalize(confirmation) == words else {
            notice = "The new words don’t match. Check the order and try again."
            return
        }
        run {
            self.transferStatus = "Encrypting and verifying selected files…"
            do {
                let file = try await library.copyFromArchive(selection, words: self.words)
                try Task.checkCancellation()
                guard library.isUnlocked else { throw StoreError.locked }
                self.preparedFile = file
            } catch {
                if !Task.isCancelled {
                    self.notice = "Couldn’t save the selection. Check available space and try again. Your backup is unchanged."
                }
            }
        }
    }

    func finishFileExport(_ id: UUID, result: Result<URL, Error>?) {
        guard preparedFile?.id == id else { return }
        preparedFile = nil
        switch result {
        case .success:
            cancelRescueCopy()
            notice = "Files accepted your encrypted backup. Use Test a backup to verify the saved copy."
        case .failure: notice = "Files couldn’t confirm the save. Check the destination before trying again."
        case nil: break
        }
    }

    func showRestore() {
        lock()
        route = .restore
    }

    private var canChooseBackup: Bool {
        switch route {
        case .backup(let library): library.isUnlocked && preparedFile == nil
        case .restore: true
        default: false
        }
    }

    func startImport() -> UUID? {
        guard canChooseBackup, operation == nil, fileRequest == nil else { return nil }
        let request = UUID()
        fileRequest = request
        return request
    }

    func finishImport(_ request: UUID, result: Result<[URL], Error>?) {
        guard canChooseBackup, fileRequest == request else { return }
        fileRequest = nil
        guard let result else { return }
        // Cancel keeps the current selection. A replacement must stand on its own.
        selectedFile = nil
        guard case .success(let urls) = result, urls.count == 1, let url = urls.first else {
            notice = "Files couldn’t open this backup. Choose another file."
            return
        }
        run {
            self.transferStatus = "Opening encrypted file…"
            let file = try await BackupFile.read(url)
            try Task.checkCancellation()
            self.selectedFile = file
        }
    }

    func rehearseBackup(words: String) {
        guard case .backup(let library) = route, library.isUnlocked, fileRequest == nil, let file = selectedFile,
              canAttempt(words) else { return }
        run {
            self.transferStatus = "Testing the backup…"
            let result = try await file.rehearse(words: words)
            try Task.checkCancellation()
            guard library.isUnlocked else { throw StoreError.locked }
            self.selectedFile = nil
            self.delay.reset()
            self.notice = switch result {
            case .empty: "The backup opened, but it contains no files to test. Your vault is unchanged."
            case .compared:
                "Backup test passed. All files verified and one file restored temporarily. Your vault is unchanged."
            }
        }
    }

    func rescueBackup(words: String) {
        guard case .restore = route, fileRequest == nil, let file = selectedFile, canAttempt(words) else { return }
        run {
            self.transferStatus = "Verifying every file…"
            let opened = try await self.store.rescue(file, words: words)
            try self.present(opened)
            self.delay.reset()
        }
    }

    func verifyBackup(words: String) {
        guard case .restore = route, fileRequest == nil, let file = selectedFile, canAttempt(words) else { return }
        run {
            self.transferStatus = "Checking backup…"
            try await file.verify(words: words)
            try Task.checkCancellation()
            self.recovery = words
            self.route = .draw
            self.delay.reset()
        }
    }

    private var selectionIsConfirmed: Bool { selectedFile != nil && recovery != nil }

    private func canAttempt(_ input: String) -> Bool {
        guard RecoveryWords.validLength(input) else { return false }
        let wait = delay.remaining()
        if wait > 0 { notice = "Please wait \(wait) seconds before trying again." }
        return wait == 0
    }

    func showPatternChange() {
        guard case .library(let library, _) = route, !library.saving, library.isUnlocked,
              let id = store.currentVaultID else { return }
        lock()
        patternChangeVault = id
        route = .recover
    }

    func showRecovery() {
        lock()
        route = .recover
    }

    func rescue(_ input: String) {
        guard case .recover = route, !changingPattern, canAttempt(input) else { return }
        run {
            do {
                let opened = try await self.store.rescue(words: input)
                try self.present(opened)
                self.delay.reset()
            } catch StoreError.noMatch {
                try Task.checkCancellation()
                self.delay.failed()
                self.notice = "No verified local copy opened. Check your words or choose a saved backup."
            }
        }
    }

    func recover(_ input: String) {
        guard case .recover = route, canAttempt(input) else { return }
        run {
            do {
                try await self.store.verifyRecovery(words: input, vaultID: self.patternChangeVault)
                try Task.checkCancellation()
                self.delay.reset()
                self.recovery = input
                self.route = .draw
            } catch StoreError.noMatch {
                try Task.checkCancellation()
                self.delay.failed()
                self.notice = self.changingPattern
                    ? "These words don’t match this vault. Check the words and their order."
                    : "These words couldn’t open a local vault. Check the words and order."
            }
        }
    }

    func cancelSetup() {
        if recovery != nil || hasExistingVault { lock() } else { welcome() }
    }

    private func present(_ opened: OpenedVault, isNew: Bool = false) throws {
        try Task.checkCancellation()
        guard store.isCurrent(opened.handle) else { throw StoreError.locked }
        let library = try SampleLibrary(store: store, opened: opened)
        if !library.fromArchive { hasExistingVault = true }
        fileRequest = nil
        selectedFile = nil
        copiedChange = nil  // Allow pasting after setup. iOS expires the item independently.
        patternChangeVault = nil
        libraryTab = .files
        recovery = nil
        pendingPattern = []
        words = ""
        route = .library(library, isNew: isNew)
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        guard operation == nil else { return }
        let token = generation
        operation = Task {
            defer {
                if generation == token {
                    operation = nil
                    transferStatus = nil
                }
            }
            do {
                try Task.checkCancellation()
                try await work()
            } catch {
                guard token == generation, !Task.isCancelled else { return }
                if let failure = error as? BackupError {
                    if failure == .wrongWords { delay.failed() }
                    if self.selectionIsConfirmed { showRestore() }
                    else if failure == .damaged { selectedFile = nil }
                    notice = failure.explanation
                    return
                }
                if case .backup = route {
                    if error as? StoreError == .locked { lock() }
                    notice = selectedFile == nil
                        ? "Vault couldn’t complete the backup operation. Check file access and available space."
                        : "The test couldn’t finish. Check available space and try again. Your vault is unchanged."
                    return
                }
                if case .restore = route {
                    notice = "Vault couldn’t read the selected file. Check access and try again."
                    return
                }
                if selectionIsConfirmed, error as? StoreError != .duplicatePattern {
                    showRestore()
                    notice = error as? StoreError == .duplicateWords
                        ? "A vault already uses these words. Choose the backup again and tap Open read-only to rescue files here."
                        : "Restore stopped. No existing vault was replaced. Check free space and try again."
                    return
                }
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
                    notice = "Local data could not be verified. Keep the existing files intact. Try Recover → Rescue files with your nine words."
                default:
                    notice = "Vault couldn’t complete this step. Unlock the device, check free space and try again."
                }
            }
        }
    }
}
