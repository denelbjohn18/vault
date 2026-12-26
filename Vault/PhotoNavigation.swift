import SwiftUI

enum PhotoGridLayout {
    static let columns = 3
    static let gap: CGFloat = 4
}

enum PhotoGridOrigin: Hashable {
    case library, search, folder(String)

    var accessibilityPrefix: String {
        switch self {
        case .library: "files"
        case .search: "search"
        case .folder: "folder"
        }
    }
}

struct PhotoGridLocation: Hashable {
    let origin: PhotoGridOrigin
    let item: Int
}

struct PhotoZoomTransition: ViewModifier {
    let source: PhotoGridLocation?
    let namespace: Namespace.ID
    let enabled: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 18, *), enabled, let source {
            content.navigationTransition(.zoom(sourceID: source, in: namespace))
        } else {
            content
        }
    }
}

struct PhotoZoomSource: ViewModifier {
    let location: PhotoGridLocation
    let namespace: Namespace.ID
    let enabled: Bool

    func body(content: Content) -> some View {
        Group {
            if #available(iOS 18, *), enabled {
                content.matchedTransitionSource(id: location, in: namespace)
            } else {
                content
            }
        }
        .background {
            GeometryReader { geometry in
                Color.clear.preference(key: PhotoGridFrames.self,
                                       value: [location: geometry.frame(in: .global)])
            }
        }
    }
}

private struct PhotoGridFrames: PreferenceKey {
    static let defaultValue: [PhotoGridLocation: CGRect] = [:]
    static func reduce(value: inout [PhotoGridLocation: CGRect], nextValue: () -> [PhotoGridLocation: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

private struct PhotoGridViewport: PreferenceKey {
    static let defaultValue = CGRect.zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

// The presenting SwiftUI tree can stop receiving updates during a full-screen cover. Keep only
// weak UIKit references and measured content geometry so paging can reveal its return tile then.
@MainActor final class PhotoGridScrollRegistry {
    private final class Entry {
        weak var scrollView: UIScrollView?
        weak var probe: UIView?
        var ids: [Int] = []
        var frames: [PhotoGridLocation: CGRect] = [:]
        var viewport = CGRect.zero
        var bottomInset: CGFloat = 0
        var gridOrigin: CGPoint?
        var cellSize = CGSize.zero
        var viewportTop: CGFloat = 0
        var viewportBottom: CGFloat = 0
        var pending: PhotoGridLocation?
    }

    private var entries: [PhotoGridOrigin: Entry] = [:]

    private func entry(for origin: PhotoGridOrigin) -> Entry {
        if let entry = entries[origin] { return entry }
        let entry = Entry()
        entries[origin] = entry
        return entry
    }

    fileprivate func attach(_ probe: UIView, origin: PhotoGridOrigin, ids: [Int]) {
        let entry = entry(for: origin)
        if entry.ids != ids {
            if !entry.ids.isEmpty { entry.frames = [:] }
            entry.ids = ids
            entry.gridOrigin = nil
        }
        var ancestor = probe.superview
        while let view = ancestor, !(view is UIScrollView) { ancestor = view.superview }
        guard let scrollView = ancestor as? UIScrollView else { return }
        if entry.scrollView !== scrollView {
            entry.gridOrigin = nil
            entry.scrollView = scrollView
        }
        entry.probe = probe
        // A preference can arrive before the representable joins its scroll view.
        if entry.gridOrigin == nil { measure(entry, origin: origin) }
        fulfillPending(entry)
    }

    fileprivate func detach(_ probe: UIView, origin: PhotoGridOrigin) {
        guard let entry = entries[origin], entry.probe === probe else { return }
        // A full-screen presentation removes the view from its window without dismantling it.
        // Only dismantling the representable unregisters this source.
        entries.removeValue(forKey: origin)
    }

    fileprivate func update(origin: PhotoGridOrigin, frames: [PhotoGridLocation: CGRect]) {
        guard !frames.isEmpty else { return }
        let entry = entry(for: origin)
        entry.frames = frames.filter { $0.key.origin == origin }
        measure(entry, origin: origin)
        fulfillPending(entry)
    }

    fileprivate func update(origin: PhotoGridOrigin, viewport: CGRect, bottomInset: CGFloat) {
        let entry = entry(for: origin)
        if viewport.width > 0, viewport.height > 0 { entry.viewport = viewport }
        entry.bottomInset = max(0, bottomInset)
        measureViewport(entry)
        fulfillPending(entry)
    }

    @discardableResult func reveal(_ location: PhotoGridLocation) -> Bool {
        let entry = entry(for: location.origin)
        entry.pending = location
        return fulfillPending(entry)
    }

    private func measure(_ entry: Entry, origin: PhotoGridOrigin) {
        guard let scrollView = entry.scrollView, let window = scrollView.window else { return }
        for (index, id) in entry.ids.enumerated() {
            guard let frame = entry.frames[PhotoGridLocation(origin: origin, item: id)],
                  frame.width > 0, frame.height > 0,
                  frame.minX.isFinite, frame.minY.isFinite,
                  frame.width.isFinite, frame.height.isFinite else { continue }
            let rect = scrollView.convert(frame, from: window)
            entry.cellSize = rect.size
            entry.gridOrigin = CGPoint(x: rect.minX - CGFloat(index % PhotoGridLayout.columns) * (rect.width + PhotoGridLayout.gap),
                                       y: rect.minY - CGFloat(index / PhotoGridLayout.columns) * (rect.height + PhotoGridLayout.gap))
            break
        }
        measureViewport(entry)
    }

    private func measureViewport(_ entry: Entry) {
        guard let scrollView = entry.scrollView, let window = scrollView.window,
              entry.viewport.width > 0, entry.viewport.height > 0 else { return }
        let viewport = scrollView.convert(entry.viewport, from: window)
        entry.viewportTop = max(0, viewport.minY - scrollView.bounds.minY)
        entry.viewportBottom = max(0, scrollView.bounds.maxY - viewport.maxY)
    }

    @discardableResult private func fulfillPending(_ entry: Entry) -> Bool {
        guard let location = entry.pending, let scrollView = entry.scrollView,
              let origin = entry.gridOrigin, let index = entry.ids.firstIndex(of: location.item),
              scrollView.bounds.height > 0, entry.cellSize.height > 0 else { return false }
        let rect = CGRect(x: origin.x + CGFloat(index % PhotoGridLayout.columns) * (entry.cellSize.width + PhotoGridLayout.gap),
                          y: origin.y + CGFloat(index / PhotoGridLayout.columns) * (entry.cellSize.height + PhotoGridLayout.gap),
                          width: entry.cellSize.width, height: entry.cellSize.height)
        let inset = scrollView.adjustedContentInset
        let top = max(inset.top, entry.viewportTop)
        let bottom = max(inset.bottom, entry.viewportBottom) + entry.bottomInset
        let usableHeight = scrollView.bounds.height - top - bottom
        guard usableHeight > 0 else { return false }
        let visible = CGRect(x: scrollView.bounds.minX, y: scrollView.bounds.minY + top,
                             width: scrollView.bounds.width, height: usableHeight)
        entry.pending = nil
        if rect.intersection(visible).height >= min(rect.height, visible.height) * 0.85 { return true }
        let minimum = -inset.top
        let maximum = max(minimum, scrollView.contentSize.height - scrollView.bounds.height + inset.bottom)
        let offset = min(maximum, max(minimum, rect.midY - top - usableHeight / 2))
        UIView.performWithoutAnimation {
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: offset), animated: false)
            scrollView.layoutIfNeeded()
        }
        return true
    }
}

// A background probe discovers only its public UIScrollView ancestor. It has no hit testing,
// accessibility content, media data, or ownership of the presenting hierarchy.
struct PhotoGridScrollProbe: UIViewRepresentable {
    let origin: PhotoGridOrigin
    let ids: [Int]
    let registry: PhotoGridScrollRegistry

    func makeUIView(context: Context) -> PhotoGridProbeView {
        let view = PhotoGridProbeView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: PhotoGridProbeView, context: Context) {
        view.origin = origin
        view.ids = ids
        view.registry = registry
        view.register()
    }

    static func dismantleUIView(_ view: PhotoGridProbeView, coordinator: ()) {
        view.registry?.detach(view, origin: view.origin)
    }
}

final class PhotoGridProbeView: UIView {
    var origin: PhotoGridOrigin = .library
    var ids: [Int] = []
    weak var registry: PhotoGridScrollRegistry?

    func register() { registry?.attach(self, origin: origin, ids: ids) }
    override func didMoveToSuperview() { super.didMoveToSuperview(); register() }
    override func didMoveToWindow() { super.didMoveToWindow(); register() }
    override func layoutSubviews() { super.layoutSubviews(); register() }
}

// Preserve the scroll offset for visible photos; mount an offscreen return tile before dismissal.
struct PhotoGridScroll<Content: View>: View {
    let origin: PhotoGridOrigin
    let returningTo: PhotoGridLocation?
    var bottomInset: CGFloat = 0
    let registry: PhotoGridScrollRegistry
    @ViewBuilder let content: () -> Content
    @State private var frames: [PhotoGridLocation: CGRect] = [:]
    @State private var viewport = CGRect.zero

    var body: some View {
        ScrollViewReader { reader in
            content()
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(key: PhotoGridViewport.self, value: geometry.frame(in: .global))
                    }
                }
                .onPreferenceChange(PhotoGridFrames.self) { next in
                    // A full-screen presentation may temporarily detach the source grid.
                    if !next.isEmpty {
                        frames = next
                        registry.update(origin: origin, frames: next)
                    }
                }
                .onPreferenceChange(PhotoGridViewport.self) { next in
                    if next.width > 0 && next.height > 0 {
                        viewport = next
                        registry.update(origin: origin, viewport: next, bottomInset: bottomInset)
                    }
                }
                .onChange(of: returningTo) { _, location in
                    guard let location, location.origin == origin, viewport.height > 0 else { return }
                    if registry.reveal(location) { return }
                    let visible = CGRect(x: viewport.minX, y: viewport.minY,
                                         width: viewport.width, height: max(0, viewport.height - bottomInset))
                    if let frame = frames[location],
                       frame.intersection(visible).height >= min(frame.height, visible.height) * 0.85 {
                        return
                    }
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { reader.scrollTo(location, anchor: .center) }
                }
        }
    }
}
