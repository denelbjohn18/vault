import SwiftUI

// Stable UIKit page identities avoid rebuilding the page collection during an interactive swipe.
struct PhotoPager: UIViewControllerRepresentable {
    let library: SampleLibrary
    let ids: [Int]
    @Binding var index: Int
    let progress: PhotoPagingProgress
    let immersive: Bool
    let toggleControls: () -> Void
    var dismissPhoto: (() -> Void)?
    var zoomChanged: ((Bool) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let pager = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal,
                                         options: [.interPageSpacing: 12])
        pager.view.backgroundColor = UIColor(Color.appCanvas)
        pager.dataSource = context.coordinator
        pager.delegate = context.coordinator
        context.coordinator.pager = pager
        context.coordinator.update(self)
        context.coordinator.observeScrolling()
        return pager
    }

    func updateUIViewController(_ pager: UIPageViewController, context: Context) {
        context.coordinator.update(self)
        context.coordinator.observeScrolling()
    }

    static func dismantleUIViewController(_ pager: UIPageViewController, coordinator: Coordinator) {
        pager.dataSource = nil
        pager.delegate = nil
        coordinator.stopObservingScrolling()
        coordinator.clear()
    }

    @MainActor final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var owner: PhotoPager
        weak var pager: UIPageViewController?
        private var pages: [Int: PhotoPageController] = [:]
        private var transitioning = false
        private var presented = -1
        private var pendingIndex: Int?
        private var lastRequestedIndex: Int
        private weak var scroll: UIScrollView?
        private var offsetObservation: NSKeyValueObservation?
        private var interactionSource: Int?
        private var transitionTarget: Int?
        private var restingOffset: CGFloat = 0
        private var previousFraction: CGFloat = 0
        private var settingPage = false

        init(_ owner: PhotoPager) {
            self.owner = owner
            lastRequestedIndex = owner.index
            super.init()
        }

        func update(_ owner: PhotoPager) {
            let changedCollection = self.owner.ids != owner.ids || self.owner.library !== owner.library
            let requestedChanged = owner.index != lastRequestedIndex
            lastRequestedIndex = owner.index
            self.owner = owner
            guard owner.library.isUnlocked, owner.ids.indices.contains(owner.index) else {
                clear()
                return
            }
            if changedCollection {
                clear()
            }
            for (position, page) in pages {
                page.state.active = position == presented
                page.state.immersive = owner.immersive
                page.state.dismissPhoto = owner.dismissPhoto
            }
            guard !transitioning else {
                // The latest filmstrip choice wins, including a return to the starting page.
                if requestedChanged { pendingIndex = owner.index }
                return
            }
            if presented != owner.index {
                let position = owner.index
                let next = page(at: position)
                settingPage = true
                pager?.setViewControllers([next], direction: position > presented ? .forward : .reverse, animated: false)
                presented = position
                settingPage = false
                settleProgress()
                reportFitted()
            }
            retainNeighbors()
        }

        func observeScrolling() {
            guard scroll == nil,
                  let scroll = pager?.view.subviews.compactMap({ $0 as? UIScrollView }).first else { return }
            self.scroll = scroll
            restingOffset = scroll.contentOffset.x
            scroll.panGestureRecognizer.addTarget(self, action: #selector(panChanged(_:)))
            offsetObservation = scroll.observe(\.contentOffset, options: [.new]) { [weak self] scroll, _ in
                // UIKit delivers its scroll-view property changes on the main thread.
                MainActor.assumeIsolated { self?.scrollChanged(scroll) }
            }
        }

        func stopObservingScrolling() {
            offsetObservation?.invalidate()
            offsetObservation = nil
            scroll?.panGestureRecognizer.removeTarget(self, action: #selector(panChanged(_:)))
            scroll = nil
        }

        private func beginProgress() {
            guard interactionSource == nil, owner.ids.indices.contains(presented) else { return }
            interactionSource = presented
            previousFraction = 0
            owner.progress.update(position: CGFloat(presented), interactive: true)
        }

        private func settleProgress() {
            interactionSource = nil
            transitionTarget = nil
            previousFraction = 0
            restingOffset = scroll?.contentOffset.x ?? 0
            owner.progress.settle(at: max(0, presented))
        }

        @objc private func panChanged(_ gesture: UIPanGestureRecognizer) {
            guard let scroll, !settingPage, owner.library.isUnlocked else { return }
            switch gesture.state {
            case .began, .changed:
                beginProgress()
                scrollChanged(scroll)
            case .ended, .cancelled, .failed:
                if !transitioning && !scroll.isDecelerating { settleProgress() }
            default:
                break
            }
        }

        private func scrollChanged(_ scroll: UIScrollView) {
            guard !settingPage, owner.library.isUnlocked, owner.ids.indices.contains(presented),
                  scroll.bounds.width > 0 else { return }
            if !transitioning && !scroll.isDragging && !scroll.isDecelerating {
                settleProgress()
                return
            }
            beginProgress()
            guard let source = interactionSource, let view = pages[source]?.viewIfLoaded,
                  view.isDescendant(of: scroll) else { return }
            // The scroll viewport includes inter-page spacing. Source geometry stays valid
            // when UIKit moves its page containers to recenter the scrolling surface.
            let sourceCenter = scroll.convert(view.bounds, from: view).midX
            let fraction = (scroll.bounds.midX - sourceCenter) / scroll.bounds.width
            let returnedToBaseline = abs(scroll.contentOffset.x - restingOffset) < 1
            if !scroll.isDragging, transitionTarget != nil, returnedToBaseline,
               abs(fraction) < 0.02, abs(previousFraction) > 0.5 {
                // A recenter can update offset before page geometry. Native completion
                // settles the exact page synchronously; don't briefly publish the old one.
                return
            }
            previousFraction = fraction
            let position = min(CGFloat(owner.ids.count - 1), max(0, CGFloat(source) + fraction))
            owner.progress.update(position: position, interactive: true)
        }

        private func page(at position: Int) -> PhotoPageController {
            if let page = pages[position] { return page }
            let id = owner.ids[position]
            let state = PhotoPageState(library: owner.library, id: id)
            state.active = position == owner.index
            state.immersive = owner.immersive
            state.dismissPhoto = owner.dismissPhoto
            state.toggleControls = { [weak self] in
                guard let self, self.presented == position else { return }
                self.owner.toggleControls()
            }
            state.zoomChanged = { [weak self] zoomed in
                guard let self, self.presented == position else { return }
                self.owner.zoomChanged?(zoomed)
            }
            let controller = PhotoPageController(position: position, state: state)
            pages[position] = controller
            state.prepare()
            return controller
        }

        private func retainNeighbors() {
            guard owner.ids.indices.contains(presented) else { return }
            let positions = Set(max(0, presented - 1)...min(owner.ids.count - 1, presented + 1))
            for position in Array(pages.keys) where !positions.contains(position) {
                pages.removeValue(forKey: position)?.state.clear()
            }
            // Prepare the current image before its neighbors compete for the decoder.
            _ = page(at: presented)
            for position in positions.sorted() {
                let page = page(at: position)
                page.state.active = position == presented
                page.state.immersive = owner.immersive
            }
        }

        func clear() {
            for page in pages.values { page.state.clear() }
            pages.removeAll()
            presented = -1
            transitioning = false
            pendingIndex = nil
            lastRequestedIndex = owner.index
            settleProgress()
        }

        private func reportFitted() {
            DispatchQueue.main.async { [weak self] in self?.owner.zoomChanged?(false) }
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                viewControllerBefore viewController: UIViewController) -> UIViewController? {
            guard owner.library.isUnlocked, let current = viewController as? PhotoPageController,
                  current.position > 0 else { return nil }
            return page(at: current.position - 1)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                viewControllerAfter viewController: UIViewController) -> UIViewController? {
            guard owner.library.isUnlocked, let current = viewController as? PhotoPageController,
                  current.position + 1 < owner.ids.count else { return nil }
            return page(at: current.position + 1)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                willTransitionTo pendingViewControllers: [UIViewController]) {
            transitioning = true
            beginProgress()
            transitionTarget = (pendingViewControllers.first as? PhotoPageController)?.position
            if let scroll { scrollChanged(scroll) }
        }

        func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            // Locking or replacing the collection can clear the pager during a swipe.
            guard transitioning, owner.library.isUnlocked, owner.ids.indices.contains(presented) else { return }
            transitioning = false
            if completed, let page = pageViewController.viewControllers?.first as? PhotoPageController {
                presented = page.position
                reportFitted()
            }
            if let requested = pendingIndex {
                pendingIndex = nil
                lastRequestedIndex = requested
                owner.index = requested
                update(owner)
            } else {
                lastRequestedIndex = presented
                owner.index = presented
                retainNeighbors()
            }
            settleProgress()
        }
    }
}

@MainActor private final class PhotoPageState: ObservableObject {
    let library: SampleLibrary
    let id: Int
    @Published var active = false
    @Published var immersive = false
    @Published var image: CGImage?
    @Published var ready = false
    var toggleControls: () -> Void = {}
    var dismissPhoto: (() -> Void)?
    var zoomChanged: ((Bool) -> Void)?
    private var preparation: Task<Void, Never>?
    var preparesImage: Bool { library.media[id]?.isImage != false }

    init(library: SampleLibrary, id: Int) {
        self.library = library
        self.id = id
    }

    func prepare() {
        guard preparesImage, let length = library.lengths[id], library.isUnlocked else { return }
        preparation = Task { [weak self, library, id] in
            let image = try? await PreviewDecoder.shared.preview(library: library, id: id, length: length, viewing: true, pdf: false)
            guard !Task.isCancelled, library.isUnlocked else { return }
            self?.image = image
            self?.ready = true
        }
    }

    func clear() {
        preparation?.cancel()
        preparation = nil
        image = nil
        active = false
    }
}

@MainActor private final class PhotoPageController: UIHostingController<PhotoPageContent> {
    let position: Int
    let state: PhotoPageState

    init(position: Int, state: PhotoPageState) {
        self.position = position
        self.state = state
        super.init(rootView: PhotoPageContent(state: state))
        view.backgroundColor = UIColor(Color.appCanvas)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError() }
}

private struct PhotoPageContent: View {
    @ObservedObject var state: PhotoPageState

    var body: some View {
        MediaPreview(library: state.library, id: state.id, viewing: state.active,
                     immersive: state.immersive, toggleControls: state.toggleControls,
                     dismissPhoto: state.dismissPhoto, preparedImage: state.image,
                     preparesPhotoExternally: state.preparesImage, photoPreparationFinished: state.ready,
                     zoomChanged: state.zoomChanged)
            .foregroundStyle(Color.ink)
            .ignoresSafeArea()
    }
}
