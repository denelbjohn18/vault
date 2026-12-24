import Testing
import UIKit
@testable import Vault

@MainActor
struct DemoSessionTests {
    let session = DemoSession()
    let first = Array(0...7)
    let second = Array(10...17)

    private func create(_ pattern: [Int], backup: Bool = false) throws -> (String, SampleLibrary) {
        session.begin()
        session.propose(pattern)
        session.confirm(pattern)
        let words = session.words
        session.chooseStorage()
        session.backupPreview = backup
        session.finish()
        guard case .library(let library, true) = session.route else { throw UnexpectedRoute() }
        #expect(session.words.isEmpty)
        return (words, library)
    }

    private struct UnexpectedRoute: Error {}

    @Test func patternsOpenIndependentLibrariesAndNeverOverwriteAnExistingOne() throws {
        let (_, a) = try create(first, backup: true)
        a.folders["Trip"] = []
        a.add([10, 10, 11, 13, 0], to: "Trip")
        a.favorites.insert(11)
        session.lock()
        let (_, b) = try create(second)
        #expect(b.samples.isEmpty && b.folders.isEmpty && b.favorites.isEmpty)
        #expect(!b.backupPreview)
        b.add([5], to: nil)
        session.begin()
        session.propose(first)
        #expect(session.notice != nil)
        session.lock()
        session.unlock(first)
        guard case .library(let reopened, false) = session.route else { throw UnexpectedRoute() }
        #expect(reopened === a)
        #expect(reopened.samples == [10, 11])
        #expect(reopened.folders["Trip"] == [10, 11])
        #expect(reopened.favorites == [11])
        #expect(reopened.backupPreview)
    }

    @Test func recoveryNormalizesSpacingAndCaseAndRejectsReorderedWords() throws {
        let (words, original) = try create(first)
        original.add([9], to: nil)
        let tokens = words.split(separator: " ")
        #expect(tokens.count == 9)
        session.showRecovery()
        session.recover(tokens.reversed().joined(separator: " "))
        #expect(session.notice != nil)
        session.showRecovery()
        session.recover(" \n" + tokens.joined(separator: " \n ").uppercased())
        session.propose(second)
        session.confirm(second)
        session.lock()
        session.unlock(first)
        guard case .unknown = session.route else { throw UnexpectedRoute() }
        session.lock()
        session.unlock(second)
        guard case .library(let reopened, false) = session.route else { throw UnexpectedRoute() }
        #expect(reopened === original)
        #expect(reopened.samples == [9])
    }

    @Test func lockDiscardsUnfinishedCreationAndPatternReset() throws {
        session.begin()
        session.propose(first)
        session.confirm(first)
        let discarded = session.words
        session.regenerate()
        #expect(discarded != session.words)
        session.lock()
        #expect(session.words.isEmpty)
        session.unlock(first)
        guard case .unknown = session.route else { throw UnexpectedRoute() }
        let (words, original) = try create(first)
        session.showRecovery()
        session.recover(words)
        session.propose(second)
        session.lock()
        session.confirm(second)
        session.unlock(first)
        guard case .library(let reopened, false) = session.route else { throw UnexpectedRoute() }
        #expect(reopened === original)
    }

    @Test func approvedAssetsLoadOnDevice() {
        let faces = ["DMSans9pt-Regular", "DMSans9pt-Medium", "DMSans9pt-SemiBold",
                     "DMSans9pt-Bold", "DMSans9pt-ExtraBold", "ManropeExtraLight-Medium",
                     "ManropeExtraLight-ExtraBold", "PlusJakartaSans-ExtraBold"]
        for name in faces {
            #expect(UIFont(name: name, size: 16) != nil, "Missing font \(name)")
        }
        for name in ["scene-welcome", "face-curious", "toast-favorite", "icon-images"]
            + (1...12).map({ "sample-\($0)" }) {
            #expect(UIImage(named: name) != nil, "Missing image \(name)")
        }
    }
}
