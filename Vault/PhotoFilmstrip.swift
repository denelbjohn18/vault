import Combine
import SwiftUI

// Receive frame-by-frame paging updates here without invalidating the photo viewer.
struct PhotoFilmstrip: UIViewControllerRepresentable {
    let library: SampleLibrary
    let ids: [Int]
    @Binding var index: Int
    let progress: PhotoPagingProgress
    let reduceMotion: Bool

    func makeUIViewController(context: Context) -> PhotoFilmstripController {
        let controller = PhotoFilmstripController()
        controller.update(self)
        return controller
    }

    func updateUIViewController(_ controller: PhotoFilmstripController, context: Context) {
        controller.update(self)
    }

    static func dismantleUIViewController(_ controller: PhotoFilmstripController, coordinator: ()) {
        controller.clear()
    }
}

@MainActor final class PhotoFilmstripController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let layout = UICollectionViewFlowLayout()
    private lazy var strip = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private var owner: PhotoFilmstrip?
    private var observation: AnyCancellable?
    private var position: CGFloat = 0
    private var viewportWidth: CGFloat = 0
    private var followsPhoto = true
    private var wasInteractive = false
    private var lastIndex = -1
    private static let stride: CGFloat = 44

    override func loadView() {
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: Self.stride, height: 48)
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        strip.backgroundColor = .clear
        strip.showsHorizontalScrollIndicator = false
        strip.contentInsetAdjustmentBehavior = .never
        strip.dataSource = self
        strip.delegate = self
        strip.register(PhotoThumbnailCell.self, forCellWithReuseIdentifier: "photo")
        strip.accessibilityLabel = "Photo thumbnails"
        strip.accessibilityIdentifier = "viewer.filmstrip"
        view = strip
    }

    func update(_ owner: PhotoFilmstrip) {
        let changed = self.owner?.ids != owner.ids || self.owner?.library !== owner.library
        let progressChanged = self.owner?.progress !== owner.progress
        let selectionChanged = lastIndex != owner.index
        lastIndex = owner.index
        self.owner = owner
        loadViewIfNeeded()
        if changed {
            position = CGFloat(owner.index)
            followsPhoto = true
            strip.reloadData()
        }
        if progressChanged {
            observation = owner.progress.$position.sink { [weak self] value in
                self?.follow(value)
            }
        }
        if selectionChanged || changed { updateVisibleThumbnails() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if viewportWidth != strip.bounds.width {
            viewportWidth = strip.bounds.width
            let side = max(0, (viewportWidth - Self.stride) / 2)
            layout.sectionInset = UIEdgeInsets(top: 0, left: side, bottom: 0, right: side)
            layout.invalidateLayout()
            strip.layoutIfNeeded()
            if followsPhoto { centerOnPosition() }
        }
        updateVisibleThumbnails()
    }

    private func follow(_ value: CGFloat) {
        guard let owner, !owner.ids.isEmpty, value.isFinite else { return }
        let next = min(CGFloat(owner.ids.count - 1), max(0, value))
        let moved = abs(next - position) > 0.0001
        let interactive = owner.progress.isInteractive
        let animate = !owner.reduceMotion && !interactive && !wasInteractive && abs(next - position) > 0.5
        position = next
        wasInteractive = interactive
        if moved { followsPhoto = true }
        guard followsPhoto, !strip.isTracking, !strip.isDragging else {
            updateVisibleThumbnails()
            return
        }
        // A new photo gesture takes priority over an old thumbnail-strip deceleration.
        if moved && strip.isDecelerating { strip.setContentOffset(strip.contentOffset, animated: false) }
        if animate {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                self.centerOnPosition()
                self.updateVisibleThumbnails()
            }
        } else {
            UIView.performWithoutAnimation {
                centerOnPosition()
                updateVisibleThumbnails()
            }
        }
    }

    private func centerOnPosition() {
        guard strip.bounds.width > 0 else { return }
        strip.setContentOffset(CGPoint(x: position * Self.stride, y: 0), animated: false)
    }

    private func updateVisibleThumbnails() {
        guard let owner else { return }
        for case let cell as PhotoThumbnailCell in strip.visibleCells {
            guard let path = strip.indexPath(for: cell), owner.ids.indices.contains(path.item) else { continue }
            let weight = max(0, 1 - abs(CGFloat(path.item) - position))
            cell.update(weight: weight, selected: path.item == owner.index)
        }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        owner?.ids.count ?? 0
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "photo", for: indexPath) as! PhotoThumbnailCell
        if let owner {
            cell.configure(library: owner.library, id: owner.ids[indexPath.item], position: indexPath.item,
                           count: owner.ids.count)
            cell.activate = { [weak self] in self?.select(indexPath.item) }
            cell.update(weight: max(0, 1 - abs(CGFloat(indexPath.item) - position)),
                        selected: indexPath.item == owner.index)
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        select(indexPath.item)
    }

    private func select(_ item: Int) {
        guard owner?.ids.indices.contains(item) == true else { return }
        followsPhoto = true
        if owner?.index == item { follow(CGFloat(item)) }
        owner?.index = item
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { followsPhoto = false }
    func scrollViewDidScroll(_ scrollView: UIScrollView) { updateVisibleThumbnails() }

    func clear() {
        observation?.cancel()
        observation = nil
        owner = nil
        for case let cell as PhotoThumbnailCell in strip.visibleCells { cell.clear() }
        strip.reloadData()
    }
}

@MainActor private final class PhotoThumbnailCell: UICollectionViewCell {
    private var preview: UIView?
    private let button = UIButton(type: .custom)
    private let outline = UIView()
    private var weight: CGFloat = 0
    var activate: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = false
        outline.isUserInteractionEnabled = false
        outline.isAccessibilityElement = false
        outline.layer.cornerRadius = 6
        outline.layer.borderWidth = 1.5
        outline.layer.borderColor = UIColor(Color.ink).cgColor
        outline.alpha = 0
        contentView.addSubview(outline)
        button.addTarget(self, action: #selector(choose), for: .touchUpInside)
        contentView.addSubview(button)
    }

    required init?(coder: NSCoder) { nil }

    @objc private func choose() { activate?() }

    func configure(library: SampleLibrary, id: Int, position: Int, count: Int) {
        clear()
        let configuration = UIHostingConfiguration {
            MediaPreview(library: library, id: id, mode: .fill, compact: true)
                .accessibilityHidden(true)
        }.margins(.all, 0)
        let hosted = configuration.makeContentView()
        hosted.isUserInteractionEnabled = false
        hosted.accessibilityElementsHidden = true
        hosted.clipsToBounds = true
        hosted.layer.cornerRadius = 3
        contentView.insertSubview(hosted, belowSubview: outline)
        preview = hosted
        button.accessibilityIdentifier = "viewer.thumbnail.\(position)"
        button.accessibilityLabel = library.displayName(id)
        button.accessibilityHint = "Item \(position + 1) of \(count)"
    }

    func update(weight: CGFloat, selected: Bool) {
        self.weight = weight
        button.isSelected = selected
        button.accessibilityTraits = selected ? [.button, .selected] : [.button]
        preview?.alpha = 0.65 + 0.35 * weight
        outline.alpha = 0.85 * weight
        layoutPreview()
    }

    override func layoutSubviews() { super.layoutSubviews(); layoutPreview() }

    private func layoutPreview() {
        button.frame = contentView.bounds
        let width = 28 + 18 * weight
        let frame = CGRect(x: (contentView.bounds.width - width) / 2,
                           y: (contentView.bounds.height - 40) / 2, width: width, height: 40)
        preview?.frame = frame
        outline.frame = frame.insetBy(dx: -2, dy: -2)
    }

    override func prepareForReuse() { super.prepareForReuse(); clear() }

    func clear() {
        preview?.removeFromSuperview()
        preview = nil
        outline.alpha = 0
        activate = nil
        button.accessibilityLabel = nil
        button.accessibilityHint = nil
        button.accessibilityIdentifier = nil
    }
}
