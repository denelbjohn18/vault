import SwiftUI

// Observe this only from the filmstrip; page selection remains a commit-time binding.
@MainActor final class PhotoPagingProgress: ObservableObject {
    @Published private(set) var position: CGFloat
    @Published private(set) var isInteractive = false

    init(position: CGFloat = 0) { self.position = position }

    func update(position: CGFloat, interactive: Bool) {
        // Subscribers to position must see the matching interaction state.
        let changedInteraction = isInteractive != interactive
        if changedInteraction { isInteractive = interactive }
        if self.position != position || changedInteraction { self.position = position }
    }

    func settle(at index: Int) { update(position: CGFloat(index), interactive: false) }
}
