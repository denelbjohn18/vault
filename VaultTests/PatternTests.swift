import Foundation
import Testing
@testable import Vault

@MainActor
struct PatternTests {
    @Test func eightUniqueDotsEnableSubmissionAndRetracingUndoesOneStep() {
        var draft = PatternDraft()
        for dot in [-1, 0, 1, 2, 3, 4, 9, 14, 14, 2, 25] { draft.select(dot) }
        #expect(draft.dots == [0, 1, 2, 3, 4, 9, 14])
        #expect(!draft.ready)

        draft.select(19)
        #expect(draft.ready)
        draft.select(14)
        #expect(!draft.ready)
        #expect(draft.dots.last == 14)
    }

    @Test(arguments: [CGFloat(320), CGFloat(288)])
    func dragUsesRowMajorIndicesAndIgnoresMovesOutsidePad(side: CGFloat) {
        var draft = PatternDraft()
        for point in [CGPoint.zero, CGPoint(x: side, y: 1), CGPoint(x: -1, y: 0),
                      CGPoint(x: side / 2, y: side / 4), CGPoint(x: 0, y: side),
                      CGPoint(x: side - 1, y: side - 1)] {
            draft.select(at: point, side: side)
        }
        #expect(draft.dots == [0, 7, 24])
    }

    @Test func mismatchedOrderClearsAttemptAndAllowsRetry() {
        let expected = [0, 1, 2, 3, 4, 9, 14, 19, 24]
        var draft = PatternDraft()
        for dot in expected.reversed() { draft.select(dot) }
        let matched = draft.confirm(expected)
        #expect(!matched)
        #expect(draft.dots.isEmpty)

        for dot in expected { draft.select(dot) }
        let retried = draft.confirm(expected)
        #expect(retried)
        #expect(draft.dots == expected)
    }
}
