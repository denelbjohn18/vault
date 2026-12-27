import Security
import SwiftUI
import UniformTypeIdentifiers
import Testing
import UIKit
@testable import Vault

@MainActor
struct VaultSessionTests {
    let service = "SessionTests." + UUID().uuidString
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let first = [0, 1, 2, 3, 4, 9, 14, 13]
    let second = [21, 22, 23, 24, 19, 14, 13, 12]
    private var defaults: UserDefaults { UserDefaults(suiteName: service)! }

    private func launch() -> VaultSession {
        VaultSession(store: OfflineStore(root: root, service: service), defaults: defaults)
    }

    private func cleanup() {
        defaults.removePersistentDomain(forName: service)
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                       kSecAttrService as String: service] as CFDictionary)
        try? FileManager.default.removeItem(at: root)
    }

    private struct UnexpectedRoute: Error {}

    @Test func changingPatternOnlyAcceptsTheSelectedVault() async throws {
        defer { cleanup() }
        let session = launch()
        func create(_ pattern: [Int]) async -> String {
            session.begin()
            session.propose(pattern)
            session.confirm(pattern)
            let words = session.words
            session.checkWords()
            session.verify(words)
            session.finish()
            await session.operation?.value
            return words
        }
        let otherWords = await create(first)
        let selectedWords = await create(second)
        guard case .library(let library, _) = session.route else { throw UnexpectedRoute() }
        session.showPatternChange()
        #expect(!library.isUnlocked && session.changingPattern)
        session.recover(otherWords)
        await session.operation?.value
        guard case .recover = session.route else { throw UnexpectedRoute() }
        #expect(session.notice != nil)
        session.notice = nil
        session.recover(selectedWords)
        await session.operation?.value
        guard case .draw = session.route else { throw UnexpectedRoute() }
        session.lock()
        #expect(!session.changingPattern)
        session.showRecovery()
        session.recover(otherWords)
        await session.operation?.value
        guard case .draw = session.route else { throw UnexpectedRoute() }
        session.lock()
    }

    @Test func privacyReaderPreservesEveryBundledParagraph() {
        let sections = PrivacyNotice.Document.privacy.sections
        #expect(sections.first == "# Privacy and deletion")
        let paragraphs = Array(sections.dropFirst())
        let outline = PrivacyNotice.Outline(paragraphs)
        let topics = outline.topics.flatMap { ["## " + $0.title] + $0.paragraphs }
        #expect(outline.introduction + topics + outline.closing == paragraphs)
        #expect(outline.topics.contains { $0.title == "How to delete your files" && !$0.paragraphs.isEmpty })
        #expect(outline.closing.first?.hasPrefix("**Effective date:**") == true)
        #expect(outline.supportAddress == "vault@denelbjohn.in")
    }

    @Test func termsAndBrandingPreserveEveryBundledParagraph() {
        for page in [PrivacyNotice.Document.terms, .branding] {
            let sections = page.sections
            #expect(sections.first?.hasPrefix("# ") == true)
            let paragraphs = Array(sections.dropFirst())
            let outline = PrivacyNotice.Outline(paragraphs)
            let topics = outline.topics.flatMap { ["## " + $0.title] + $0.paragraphs }
            #expect(outline.introduction + topics + outline.closing == paragraphs)
            #expect(!outline.introduction.isEmpty)
            #expect(!outline.topics.isEmpty)
            if page == .terms { #expect(outline.closing.first?.hasPrefix("**Effective date:**") == true) }
        }
    }

    @Test func licenseRetainsAllClausesAndAppendix() throws {
        let sections = PrivacyNotice.Document.license.sections
        let outline = try #require(LicenseReader.Outline(sections))
        let text = outline.header + [outline.scope] + outline.topics.flatMap { [$0.title] + $0.paragraphs }
        func words(_ lines: [String]) -> [Substring] {
            lines.joined(separator: " ").split(whereSeparator: \.isWhitespace)
        }
        #expect(words(text) == words(sections))
        #expect(outline.topics.count == 10)
        #expect(outline.topics.last?.title == "APPENDIX:")
        #expect(LicenseReader.Outline(Array(sections.prefix(3))) == nil)
        for credit in LicenseReader.credits {
            #expect(PrivacyNotice.bundledText(credit.file)?.isEmpty == false)
        }
    }

    @Test func policyAddressesStayReadableWithoutActiveLinks() {
        let rendered = PrivacyNotice.bodyText("""
        [Terms](terms.md) [License](../../LICENSE) [Policy](https://example.org/privacy)
        [Policy again](https://example.org/privacy) [Contact](mailto:test@example.org)
        [Other](http://example.org) [Private](https://user@example.org/path)
        """)
        #expect(rendered.addresses == ["https://example.org/privacy"])
        #expect(rendered.body.runs.allSatisfy { $0.link == nil })
        #expect(String(rendered.body.characters).contains("Terms License Policy"))
    }

    @Test func restartRecoverAndExportPreservesOriginalPNG() async throws {
        defer { cleanup() }
        let session = launch()
        session.start()
        await session.operation?.value
        guard case .welcome = session.route else { throw UnexpectedRoute() }
        #expect(!session.hasExistingVault)
        session.begin()
        session.propose(first)
        session.confirm(first)
        let words = session.words
        #expect(RecoveryWords.validLength(words))
        session.checkWords()
        session.verify("this is a different collection of nine test words")
        #expect(session.notice != nil)
        guard case .verifyWords = session.route else { throw UnexpectedRoute() }
        session.notice = nil
        session.verify(words.uppercased())
        session.finish()
        await session.operation?.value
        guard case .library(let library, true) = session.route else { throw UnexpectedRoute() }
        #expect(session.hasExistingVault)
        #expect(session.words.isEmpty && session.pendingPattern.isEmpty)
        session.hideTrail = true
        let created = await library.change { $0.folders["Trip"] = [] }
        #expect(created)
        try await library.add([10, 11], to: "Trip")
        let changed = await library.change {
            $0.favorites.insert(10)
            $0.hideFilenames = true
            $0.hideCovers = true
        }
        #expect(changed)
        session.lock()
        #expect(library.lengths.isEmpty && library.samples.isEmpty)
        // Dismissing import views may still hold a reference after the catalog is cleared.
        #expect(!library.isUnlocked && library.hideFilenames)

        let reopened = launch()
        #expect(reopened.hideTrail)
        reopened.start()
        await reopened.operation?.value
        guard case .unlock = reopened.route else { throw UnexpectedRoute() }
        reopened.showRecovery()
        reopened.recover("\n" + words.uppercased() + " ")
        await reopened.operation?.value
        guard case .draw = reopened.route else { throw UnexpectedRoute() }
        reopened.propose(second)
        reopened.confirm(second)
        await reopened.operation?.value
        guard case .library(let restored, false) = reopened.route else { throw UnexpectedRoute() }
        #expect(restored.folders["Trip"] == [10, 11])
        #expect(restored.favorites == [10] && restored.hideFilenames)
        #expect(restored.catalog.hideCovers == true)
        let review = ExportSession()
        review.review([10], originals: [10: try await restored.original(10)]) { restored.isUnlocked }
        let file = try #require(review.files.first)
        let source = try #require(Bundle.main.url(forResource: "fixture-10", withExtension: "png"))
        let exported = try file.original()
        #expect(exported == (try Data(contentsOf: source)))
        reopened.lock()
        #expect(throws: CancellationError.self) { try file.original() }
        review.clear()
        reopened.unlock(first)
        await reopened.operation?.value
        guard case .unknown = reopened.route else { throw UnexpectedRoute() }
    }

    @Test func manualBackupAndFreshRestoreThroughSession() async throws {
        let destination = VaultSessionTests()
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString + ".vaultbackup")
        defer {
            cleanup()
            destination.cleanup()
            try? FileManager.default.removeItem(at: file)
        }
        let session = launch()
        session.begin()
        session.propose(first)
        session.confirm(first)
        let words = session.words
        session.checkWords()
        session.verify(words)
        session.finish()
        await session.operation?.value
        guard case .library(let source, _) = session.route else { throw UnexpectedRoute() }
        try await source.add([10, 11], to: nil)
        session.showBackup()
        session.backUp(words: "one two three four five six seven eight nine")
        await session.operation?.value
        #expect(session.notice != nil && session.preparedFile == nil)
        session.notice = nil
        session.backUp(words: words)
        await session.operation?.value
        let backup = try #require(session.preparedFile)
        #expect(!backup.isLegacy)
        try FileManager.default.copyItem(at: backup.url, to: file)
        session.finishFileExport(backup.id, result: .success(file))
        #expect(session.preparedFile == nil)
        session.lock()
        #expect(!source.isUnlocked && source.samples.isEmpty)
        #expect(source.hideFilenames)

        let fresh = destination.launch()
        fresh.showRestore()
        let request = try #require(fresh.startImport())
        fresh.finishImport(request, result: .success([file]))
        await fresh.operation?.value
        #expect(fresh.selectedFile?.id == backup.id)
        #expect(fresh.selectedFile?.source?.name == file.lastPathComponent)
        let fileBytes = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize
        #expect(fresh.selectedFile?.source?.byteCount == fileBytes)
        let change = try #require(fresh.startImport())
        fresh.verifyBackup(words: words)
        #expect(fresh.operation == nil)
        fresh.finishImport(change, result: nil)
        #expect(fresh.selectedFile?.id == backup.id)
        fresh.verifyBackup(words: "one two three four five six seven eight nine")
        await fresh.operation?.value
        #expect(fresh.notice != nil)
        #expect(!FileManager.default.fileExists(atPath: destination.root.path))
        fresh.notice = nil
        fresh.verifyBackup(words: words)
        await fresh.operation?.value
        guard case .draw = fresh.route else { throw UnexpectedRoute() }
        fresh.propose(second)
        fresh.confirm(second)
        await fresh.operation?.value
        guard case .library(let restored, false) = fresh.route else { throw UnexpectedRoute() }
        #expect(restored.samples == [10, 11] && fresh.selectedFile == nil)
        #expect(!restored.hideFilenames)
        let url = try #require(Bundle.main.url(forResource: "fixture-10", withExtension: "png"))
        #expect(try await restored.original(10) == Data(contentsOf: url))
        fresh.lock()
        let relaunch = destination.launch()
        relaunch.unlock(second)
        await relaunch.operation?.value
        guard case .library(let current, false) = relaunch.route else { throw UnexpectedRoute() }
        #expect(current.samples == [10, 11])
    }

    @Test func rehearsalPreservesOpenVaultAndDropsTemporaryCopy() async throws {
        let install = BackupRestoreTests.Installation()
        defer { install.cleanup(); cleanup() }
        let session = VaultSession(store: install.launch(), defaults: defaults)
        session.begin()
        session.propose(first)
        session.confirm(first)
        let words = session.words
        session.checkWords()
        session.verify(words)
        session.finish()
        await session.operation?.value
        guard case .library(let library, _) = session.route else { throw UnexpectedRoute() }
        try await library.add([10, 11], to: nil)
        let backup = try await library.makeBackup(words: words)
        try #require(await library.change { $0.favorites = [11] })
        let before = try install.files()
        let original = try Data(contentsOf: backup.url)
        session.showBackup()
        let request = try #require(session.startImport())
        session.finishImport(request, result: .success([backup.url]))
        await session.operation?.value
        let copy = try #require(session.selectedFile?.url)
        let change = try #require(session.startImport())
        session.rehearseBackup(words: words)
        #expect(session.operation == nil)
        session.finishImport(change, result: nil)
        #expect(session.selectedFile?.url == copy)
        session.verifyBackup(words: words)
        #expect(session.operation == nil)
        session.rehearseBackup(words: "one two three four five six seven eight nine")
        await session.operation?.value
        #expect(session.notice != nil && session.selectedFile != nil)
        session.notice = nil
        session.rehearseBackup(words: words)
        await session.operation?.value
        #expect(session.notice?.contains("test passed") == true)
        #expect(session.selectedFile == nil && !FileManager.default.fileExists(atPath: copy.path))
        #expect(try install.files() == before)
        #expect(try Data(contentsOf: backup.url) == original)
        #expect(library.isUnlocked && library.favorites == [11])
        let retry = try #require(session.startImport())
        session.finishImport(retry, result: .success([backup.url]))
        await session.operation?.value
        session.rehearseBackup(words: words)
        let pending = session.operation
        session.lock()
        await pending?.value
        #expect(session.notice == nil && session.selectedFile == nil)
        #expect(!library.isUnlocked && library.favorites.isEmpty)
        #expect(try install.files() == before)
    }

    @Test func backingOutOfRestoreOnFirstLaunchReturnsToWelcome() async throws {
        defer { cleanup() }
        let session = launch()
        session.start()
        await session.operation?.value
        session.showRestore()
        session.cancelSetup()
        guard case .welcome = session.route else { throw UnexpectedRoute() }
    }

    @Test func staleFilesCallbacksAfterCancellationOrLockAreIgnored() throws {
        defer { cleanup() }
        let session = launch()
        session.showRestore()
        let canceled = try #require(session.startImport())
        session.finishImport(canceled, result: nil)
        let stale = try #require(session.startImport())
        session.lock()
        session.showRestore()
        let current = try #require(session.startImport())
        session.finishImport(canceled, result: .success([root]))
        session.finishImport(stale, result: .success([root]))
        session.finishFileExport(stale, result: .success(root))
        #expect(session.notice == nil && session.operation == nil && session.selectedFile == nil)
        #expect(session.startImport() == nil)
        session.finishImport(current, result: nil)
        #expect(session.startImport() != nil)
    }

    @Test func lockCancelsBackupBeforePublication() async throws {
        defer { cleanup() }
        let session = launch()
        session.begin()
        session.propose(first)
        session.confirm(first)
        let words = session.words
        session.checkWords()
        session.verify(words)
        session.finish()
        await session.operation?.value
        session.showBackup()
        session.backUp(words: words)
        let task = try #require(session.operation)
        session.lock()
        await task.value
        #expect(session.transferStatus == nil && session.preparedFile == nil)
        guard case .unlock = session.route else { throw UnexpectedRoute() }
    }

    @Test func cancelledSwipeAfterLockCannotPublishAnInvalidIndex() async throws {
        defer { cleanup() }
        let session = launch()
        session.begin()
        session.propose(first)
        session.confirm(first)
        session.checkWords()
        session.verify(session.words)
        session.finish()
        await session.operation?.value
        guard case .library(let library, _) = session.route else { throw UnexpectedRoute() }
        try await library.add([10, 11], to: nil)

        var index = 0
        let viewer = PhotoPager(library: library, ids: library.samples,
                                index: Binding(get: { index }, set: { index = $0 }),
                                progress: PhotoPagingProgress(), immersive: false, toggleControls: {})
        let coordinator = viewer.makeCoordinator()
        let pager = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        coordinator.pager = pager
        coordinator.update(viewer)
        let previous = try #require(pager.viewControllers?.first)
        let next = try #require(coordinator.pageViewController(pager, viewControllerAfter: previous))
        coordinator.pageViewController(pager, willTransitionTo: [next])
        session.lock()
        coordinator.update(viewer)
        coordinator.pageViewController(pager, didFinishAnimating: true,
                                       previousViewControllers: [previous], transitionCompleted: false)
        #expect(index == 0)
    }

    @Test func unfinishedSetupAndLateCompletionStayLocked() async throws {
        defer { cleanup() }
        let session = launch()
        session.begin()
        session.propose(first)
        session.confirm(first)
        session.checkWords()
        session.verify(session.words)
        session.finish()
        let pending = session.operation
        session.lock()
        await pending?.value
        guard case .unlock = session.route else { throw UnexpectedRoute() }
        #expect(session.words.isEmpty && session.pendingPattern.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: root.path))
    }

    @Test func recoveryCopyOnlyDuringSetupAndNeverClearsAnotherItem() throws {
        defer { cleanup() }
        // Use a new named pasteboard for each case. iOS can retire it when the last item is cleared.
        for action in ["regenerate", "lock", "replace"] {
            let board = UIPasteboard.withUniqueName()
            let session = VaultSession(store: OfflineStore(root: root, service: service),
                                       defaults: defaults, pasteboard: board)
            session.begin()
            #expect(!session.copyWords())
            session.propose(first)
            session.confirm(first)
            #expect(!board.hasStrings)
            #expect(!session.hasCopiedWords)
            #expect(session.copyWords())
            #expect(session.hasCopiedWords)
            let matches = board.string == session.words && RecoveryWords.validLength(session.words)
            #expect(matches)
            if action == "replace" {
                board.string = "unrelated"
                session.retryDrawing()
                #expect(board.string == "unrelated")
                UIPasteboard.remove(withName: board.name)
            } else {
                if action == "regenerate" { session.regenerate() } else { session.lock() }
                let current = UIPasteboard(name: board.name, create: false)
                #expect(current?.hasStrings != true)
            }
            #expect(!session.hasCopiedWords)
        }
    }

    @Test func setupReturnsToSameWordsAndCanFinishAfterSwitchingApps() async throws {
        defer { cleanup() }
        let board = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: board.name) }
        let store = OfflineStore(root: root, service: service)
        let session = VaultSession(store: store, defaults: defaults, pasteboard: board)
        session.begin()
        session.propose(first)
        session.confirm(first)
        let original = session.words
        #expect(session.copyWords())
        let now = ContinuousClock.now
        let idle = session.idleDeadline
        session.enterBackground(at: now)
        let matches = board.string == original && RecoveryWords.validLength(original)
        #expect(matches)
        let alreadySaved = try await store.hasVaults()
        #expect(!alreadySaved)
        session.enterBackground(at: now.advanced(by: .seconds(10)))
        #expect(session.wordsReturnBy == now.advanced(by: .seconds(60)))
        session.becomeActive(at: now.advanced(by: .seconds(59)))
        guard case .words = session.route else { throw UnexpectedRoute() }
        let resumed = session.words == original && session.pendingPattern == first
        #expect(resumed)
        #expect(session.wordsReturnBy == nil && session.idleDeadline == idle)
        session.checkWords()
        session.verify(original)
        session.finish()
        await session.operation?.value
        guard case .library = session.route else { throw UnexpectedRoute() }
        session.enterBackground()
        session.becomeActive()
        guard case .unlock = session.route else { throw UnexpectedRoute() }
    }

    @Test func expiredSetupCannotReappearAndNewClipboardItemsSurvive() throws {
        defer { cleanup() }
        for replaceCopy in [false, true] {
            let board = UIPasteboard.withUniqueName()
            let session = VaultSession(store: OfflineStore(root: root, service: service),
                                       defaults: defaults, pasteboard: board)
            session.begin()
            session.propose(first)
            session.confirm(first)
            #expect(session.copyWords())
            let start = ContinuousClock.now
            session.enterBackground(at: start)
            if replaceCopy { board.string = "unrelated" }
            let cutoff = start.advanced(by: .seconds(60))
            session.activity(at: cutoff)
            session.becomeActive(at: cutoff)
            guard case .welcome = session.route else { throw UnexpectedRoute() }
            #expect(session.words.isEmpty && session.pendingPattern.isEmpty)
            #expect(session.wordsReturnBy == nil && session.idleDeadline == nil)
            let current = UIPasteboard(name: board.name, create: false)
            if replaceCopy {
                let kept = current?.string == "unrelated"
                #expect(kept)
                UIPasteboard.remove(withName: board.name)
            } else {
                #expect(current?.hasStrings != true)
            }
        }
    }

    @Test func setupPauseRespectsIdleLimitAndExplicitLock() throws {
        defer { cleanup() }
        let session = launch()
        session.begin()
        session.propose(first)
        session.confirm(first)
        let idle = try #require(session.idleDeadline)
        session.enterBackground(at: idle.advanced(by: .seconds(-5)))
        #expect(session.wordsReturnBy == idle)
        session.lock()
        session.becomeActive()
        guard case .unlock = session.route else { throw UnexpectedRoute() }
        #expect(session.words.isEmpty && session.pendingPattern.isEmpty && session.wordsReturnBy == nil)

        session.begin()
        session.propose(first)
        session.confirm(first)
        session.checkWords()
        session.enterBackground()
        session.becomeActive()
        guard case .unlock = session.route else { throw UnexpectedRoute() }
        #expect(session.words.isEmpty && session.pendingPattern.isEmpty && session.wordsReturnBy == nil)
    }

    @Test func activityRenewsIdleDeadlineAndExpiredSessionClearsSecrets() throws {
        defer { cleanup() }
        let session = launch()
        #expect(session.idleLimit == .two && session.idleDeadline == nil)
        session.begin()
        session.propose(first)
        session.confirm(first)
        session.idleLimit = .one
        #expect(launch().idleLimit == .one)
        let now = ContinuousClock.now
        session.activity(at: now)
        #expect(session.idleDeadline == now.advanced(by: .seconds(60)))
        session.activity(at: now.advanced(by: .seconds(30)))
        let renewed = try #require(session.idleDeadline)
        #expect(renewed == now.advanced(by: .seconds(90)))
        #expect(!session.words.isEmpty)
        session.activity(at: renewed)
        guard case .unlock = session.route else { throw UnexpectedRoute() }
        #expect(session.idleDeadline == nil && session.words.isEmpty && session.pendingPattern.isEmpty)
        session.recordingChanged(true)
        #expect(session.idleDeadline == nil)
    }

    @Test func recordingPausesIdleLockButCannotPreventExplicitLock() async throws {
        defer { cleanup() }
        let session = launch()
        session.begin()
        session.propose(first)
        session.confirm(first)
        session.checkWords()
        session.verify(session.words)
        session.finish()
        await session.operation?.value
        guard case .library(let library, _) = session.route else { throw UnexpectedRoute() }
        session.recordingChanged(true)
        #expect(session.idleDeadline == nil)
        session.recordingChanged(false)
        #expect(session.idleDeadline != nil)
        session.recordingChanged(true)
        session.lock()
        session.recordingChanged(false)
        #expect(!library.isUnlocked && session.idleDeadline == nil)
        session.unlock(first)
        await session.operation?.value
        #expect(session.idleDeadline != nil)
        session.lock()
    }

    @Test func delaySurvivesReopeningAndExpires() {
        defer { cleanup() }
        let delay = RecoveryDelay(defaults: defaults)
        let now = Date(timeIntervalSince1970: 12345)
        for _ in 0..<3 { delay.failed(at: now) }
        let next = RecoveryDelay(defaults: defaults)
        #expect(next.remaining(at: now) == 10)
        #expect(next.remaining(at: now.addingTimeInterval(10)) == 0)
        next.reset()
        #expect(next.remaining(at: now) == 0)
    }

    @Test func invalidCatalogCannotPublishAPartialLibrary() {
        let catalog = LibraryCatalog(samples: [1, 2], favorites: [3])
        #expect(throws: StoreError.corrupt) { try catalog.validate(resourceIDs: []) }
    }

    @Test func approvedAssetsLoadOnDevice() {
        let faces = ["DMSans9pt-Regular", "DMSans9pt-Medium", "DMSans9pt-SemiBold",
                     "DMSans9pt-Bold", "DMSans9pt-ExtraBold", "ManropeExtraLight-Medium",
                     "ManropeExtraLight-ExtraBold", "PlusJakartaSans-ExtraBold"]
        for name in faces {
            #expect(UIFont(name: name, size: 16) != nil, "Missing font \(name)")
        }
        for id in 1...12 {
            #expect(Bundle.main.url(forResource: "fixture-\(id)", withExtension: "png") != nil)
        }
        for name in ["scene-welcome", "face-curious", "toast-favorite", "icon-images"]
            + (1...12).map({ "sample-\($0)" }) {
            #expect(UIImage(named: name) != nil, "Missing image \(name)")
        }
    }
}
