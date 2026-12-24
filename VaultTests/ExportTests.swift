import CryptoKit
import CoreTransferable
import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Vault

@MainActor
struct ExportTests {
    private let session = ExportSession()
    private let destination = URL(fileURLWithPath: "/synthetic/Sample-10.png")

    private func sample(_ id: Int) throws -> Data {
        let url = try #require(Bundle.main.url(forResource: "fixture-\(id)", withExtension: "png"))
        return try Data(contentsOf: url)
    }

    @Test func exportedFixturesAreByteIdenticalToSourceFiles() async throws {
        // SHA-256 of the 12 repository PNGs concatenated in numeric order, before Xcode processes them.
        var digest = SHA256()
        for id in 1...12 {
            let original = try sample(id)
            let item = try #require(ExportItem(id: id, data: original))
            if #available(iOS 18.2, *) {
                digest.update(data: try await item.exported(as: .png))
            } else {
                digest.update(data: try item.original())
            }
        }
        let hex = digest.finalize().map { String(format: "%02x", $0) }.joined()
        #expect(hex == "d1f60919f669198371dd2e7d905fff60f46fbea96fff61bb34a0b625fa11ea0c")
    }

    @Test func transfersOnlyReviewedOriginalsInDisplayOrder() async throws {
        let originals = try [1: sample(1), 3: sample(3), 10: sample(10)]
        session.review([10, 3], originals: originals)
        #expect(!session.presenting)
        #expect(session.files.map(\.filename) == ["Sample-10.png", "Sample-3.png"])
        let files = session.files
        for file in files {
            #expect(!file.hasGPS && !file.hasCamera)
            let data = try file.original()
            #expect(data == originals[file.id])
            if #available(iOS 18.2, *) {
                let exported = try await file.exported(as: .png)
                #expect(exported == originals[file.id])
                #expect(file.suggestedFilename == file.filename)
            }
        }
        session.complete(.success([destination, URL(fileURLWithPath: "/synthetic/Sample-3.png")]))
        #expect(session.outcome == .saved)
        #expect(files.allSatisfy { $0.data == nil })
    }

    @Test func refusesMissingInvalidOrRepeatedItemsWithoutExportingASubset() throws {
        let originals = try [1: sample(1), 2: Data("not an image".utf8)]
        for selection in [[], [1, 3], [1, 2], [1, 1]] {
            session.review(selection, originals: originals)
            #expect(session.outcome == .unavailable)
            #expect(session.files.isEmpty && !session.presenting)
        }
    }

    @Test func cancellationFailureAndShortWriteRequireFreshReview() throws {
        let originals = try [10: sample(10), 3: sample(3)]
        session.review([10], originals: originals)
        let canceled = try #require(session.files.first)
        session.cancel()
        #expect(session.outcome == .canceled)
        #expect(throws: CancellationError.self) { try canceled.original() }
        session.review([10], originals: originals)
        #expect(session.outcome == nil && !session.presenting)
        session.complete(.failure(CocoaError(.fileWriteOutOfSpace)))
        #expect(session.outcome == .failed && session.files.isEmpty)
        session.review([10, 3], originals: originals)
        session.complete(.success([destination]))
        #expect(session.outcome == .failed && session.files.isEmpty)
    }

    @Test func privateNamesAndUnexpectedPathsNeverReachExportSuggestions() {
        let media = [13: MediaMetadata(name: "Dinner with family.mp4", typeIdentifier: "public.mpeg-4")]
        session.review([13], originals: [:], media: media, hide: true)
        #expect(session.files.first?.filename == "Item-13.mp4")
        session.review([13], originals: [:], media: [13: MediaMetadata(name: "../unsafe", typeIdentifier: "public.data")])
        #expect(session.files.isEmpty && session.outcome == .unavailable)
    }

    @Test func lockDeniesPendingReadsAndIgnoresLateCallbacks() throws {
        session.review([10], originals: [10: try sample(10)])
        let pending = try #require(session.files.first)
        session.presenting = true
        session.clear()
        #expect(!session.presenting && session.files.isEmpty)
        #expect(throws: CancellationError.self) { try pending.original() }
        session.complete(.success([destination]))
        session.cancel()
        #expect(session.outcome == nil)
    }
}
