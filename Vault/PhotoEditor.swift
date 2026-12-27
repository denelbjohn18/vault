import SwiftUI
import CoreImage
import ImageIO
import UniformTypeIdentifiers

struct PhotoEditAdjustments: Equatable, Sendable {
    var quarterTurns = 0
    var mirrored = false
    var square = false
    var isIdentity: Bool { quarterTurns % 4 == 0 && !mirrored && !square }

    mutating func rotateClockwise() {
        // Rotation is rendered before the flip, which reverses its visible direction.
        quarterTurns = (quarterTurns + (mirrored ? 3 : 1)) % 4
    }
}

enum PhotoEditError: LocalizedError, Equatable {
    case unsupported, tooLarge, outputTooLarge, unavailable

    var errorDescription: String? {
        switch self {
        case .unsupported: "Editing supports single still photos. This item can’t be edited here."
        case .tooLarge: "This photo is too large to edit here at its original resolution. You can export the original to edit it elsewhere."
        case .outputTooLarge: "This edited copy is too large for Vault’s photo previews. Try a square crop, or export the original to edit elsewhere. Nothing was saved and your original is unchanged."
        case .unavailable: "This photo couldn’t be prepared. Your original is unchanged."
        }
    }
}

// All decoding and transforms stay in memory. Saving uses the existing encrypted import staging.
actor PhotoEditProcessor {
    static let shared = PhotoEditProcessor()
    static let byteLimit = 24 * 1024 * 1024
    // Saved copies must also fit the existing library thumbnail decoder's 8 MiB limit.
    static let outputByteLimit = 8 * 1024 * 1024
    static let pixelLimit = 20_000_000
    private let context = CIContext(options: [.cacheIntermediates: false])

    func decode(_ data: Data) throws -> CGImage {
        try Task.checkCancellation()
        guard data.count <= Self.byteLimit else { throw PhotoEditError.tooLarge }
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetStatus(source) == .statusComplete,
              CGImageSourceGetCount(source) == 1,
              let sourceType = CGImageSourceGetType(source) as String?,
              [UTType.jpeg, .png, .heic, .heif, .tiff, .gif, .webP].contains(where: { $0.identifier == sourceType }),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { throw PhotoEditError.unsupported }
        guard width <= Self.pixelLimit / height else { throw PhotoEditError.tooLarge }
        guard let raw = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { throw PhotoEditError.unavailable }
        let orientation = properties[kCGImagePropertyOrientation] as? Int32 ?? 1
        let upright = CIImage(cgImage: raw).oriented(forExifOrientation: orientation)
        guard let image = context.createCGImage(upright, from: upright.extent) else { throw PhotoEditError.unavailable }
        try Task.checkCancellation()
        return image
    }

    private func transformed(_ image: CGImage, adjustments: PhotoEditAdjustments) -> CIImage {
        let orientations: [Int32] = [1, 6, 3, 8]
        var result = CIImage(cgImage: image).oriented(forExifOrientation: orientations[(adjustments.quarterTurns % 4 + 4) % 4])
        if adjustments.mirrored { result = result.oriented(forExifOrientation: 2) }
        if adjustments.square {
            let side = min(result.extent.width, result.extent.height)
            result = result.cropped(to: CGRect(x: floor(result.extent.midX - side / 2),
                                               y: floor(result.extent.midY - side / 2), width: side, height: side))
        }
        return result.transformed(by: CGAffineTransform(translationX: -result.extent.minX, y: -result.extent.minY))
    }

    func preview(_ image: CGImage, adjustments: PhotoEditAdjustments) throws -> CGImage {
        try Task.checkCancellation()
        var result = transformed(image, adjustments: adjustments)
        let scale = min(1, 1600 / max(result.extent.width, result.extent.height))
        result = result.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let output = context.createCGImage(result, from: result.extent.integral) else { throw PhotoEditError.unavailable }
        try Task.checkCancellation()
        return output
    }

    func savedCopy(_ image: CGImage, adjustments: PhotoEditAdjustments,
                   reservation: ImportReservation? = nil) throws -> MediaSource {
        try Task.checkCancellation()
        let result = transformed(image, adjustments: adjustments)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let data = context.pngRepresentation(of: result, format: .RGBA8, colorSpace: colorSpace)
        else { throw PhotoEditError.unavailable }
        try Task.checkCancellation()
        guard data.count <= Self.outputByteLimit else { throw PhotoEditError.outputTooLarge }
        let metadata = MediaMetadata(name: "Edited photo.png", typeIdentifier: UTType.png.identifier)
        return try MediaStaging(reservation: reservation).copy(.legacy(data), metadata: metadata)
    }
}

struct PhotoEditor: View {
    let library: SampleLibrary
    let id: Int
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSize
    @State private var original: CGImage?
    @State private var preview: CGImage?
    @State private var adjustments = PhotoEditAdjustments()
    @State private var failure: String?
    @State private var saving = false
    @State private var rendering = false
    @State private var renderTask: Task<Void, Never>?
    @State private var saveTask: Task<Void, Never>?

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize || verticalSize == .compact {
                ScrollView { content(scrolls: true) }
                    .scrollBounceBehavior(.basedOnSize)
            } else {
                content(scrolls: false)
            }
        }
        .padding(.top, 8).padding(.bottom, 12)
        .font(.dm(15)).foregroundStyle(Color.ink).tint(Color.ink)
        .background(Color.appCanvas.ignoresSafeArea())
        .interactiveDismissDisabled(saving)
        .task { await load() }
        .onChange(of: adjustments) { _, _ in refresh() }
        .onChange(of: phase) { _, next in if next != .active { close() } }
        .onChange(of: library.isUnlocked) { _, unlocked in if !unlocked { close() } }
        .onDisappear { clear() }
        .alert("Couldn’t save the copy", isPresented: Binding(get: { failure != nil && original != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(failure ?? "Your original is unchanged.") }
    }

    private var canSave: Bool {
        original != nil && !adjustments.isIdentity && !saving && !rendering && library.isUnlocked
    }

    private var cancelButton: some View {
        Button("Cancel", action: close)
            .font(.dm(15, .medium)).fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .background(.white, in: Capsule()).buttonStyle(.plain)
    }

    private var saveButton: some View {
        Button("Save copy", action: save)
            .font(.dm(15, .semibold)).fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .background(.white, in: Capsule()).buttonStyle(.plain)
            .disabled(!canSave).opacity(canSave ? 1 : 0.35)
            .accessibilityIdentifier("editor.save")
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                cancelButton
                Spacer(minLength: 0)
                Text("Edit photo").font(.dm(18, .bold)).fixedSize()
                Spacer(minLength: 0)
                saveButton
            }
            VStack(spacing: 12) {
                Text("Edit photo").font(.dm(18, .bold))
                cancelButton
                saveButton
            }
        }
    }

    private func content(scrolls: Bool) -> some View {
        VStack(spacing: 16) {
            header

            ZStack {
                if let preview {
                    Image(decorative: preview, scale: 1).resizable().scaledToFit()
                        .accessibilityLabel("Edited photo preview")
                        .accessibilityIdentifier("editor.preview")
                } else if let failure {
                    ContentUnavailableView {
                        Label("Can’t edit this photo", systemImage: "photo").font(.dm(20, .semibold))
                    } description: {
                        Text(failure).font(.dm(15)).foregroundStyle(Color.secondaryInk)
                    }
                    .fixedSize(horizontal: false, vertical: scrolls)
                } else {
                    ProgressView("Preparing photo").font(.dm(15))
                }
                if saving {
                    ProgressView("Saving encrypted copy").font(.dm(15, .medium))
                        .padding().background(.white, in: .rect(cornerRadius: 18))
                }
            }
            .frame(maxWidth: .infinity, minHeight: scrolls ? 220 : 160,
                   maxHeight: scrolls ? (preview == nil && failure != nil ? nil : 220) : .infinity)

            if original != nil {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { adjustmentButtons }
                    VStack(spacing: 10) { adjustmentButtons }
                }
                .disabled(saving || rendering)
                Button("Reset") { adjustments = PhotoEditAdjustments() }
                    .font(.dm(15, .medium)).padding(.horizontal, 20).frame(minHeight: 44)
                    .background(.white, in: Capsule()).buttonStyle(.plain)
                    .disabled(adjustments.isIdentity || saving || rendering)
                    .opacity(adjustments.isIdentity || saving || rendering ? 0.35 : 1)
                Text("Saves a separate PNG in this vault. The original stays unchanged. The copy has no original location or camera details.")
                    .font(.dm(13)).foregroundStyle(Color.secondaryInk).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16).frame(maxWidth: 560).frame(maxWidth: .infinity)
    }

    @ViewBuilder private var adjustmentButtons: some View {
        editButton("Rotate", icon: "rotate.right") { adjustments.rotateClockwise() }
        editButton("Flip", icon: "arrow.left.and.right.righttriangle.left.righttriangle.right") { adjustments.mirrored.toggle() }
        editButton(adjustments.square ? "Uncrop" : "Square", icon: "crop") { adjustments.square.toggle() }
    }

    private func editButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.dm(20, .medium))
                Text(title).font(.dm(15, .medium)).fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(minWidth: 66, minHeight: 64)
            .background(.white, in: .rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(title == "Rotate" ? "editor.rotate" : title == "Flip" ? "editor.flip" : "editor.crop")
    }

    private func load() async {
        do {
            guard library.isUnlocked, phase == .active,
                  library.media[id]?.motionID == nil,
                  library.media[id]?.isImage != false,
                  let length = library.lengths[id], length > 0 else { throw PhotoEditError.unsupported }
            guard length <= UInt64(PhotoEditProcessor.byteLimit) else { throw PhotoEditError.tooLarge }
            var data = Data(capacity: Int(length))
            var offset: UInt64 = 0
            while offset < length {
                let end = min(length, offset + UInt64(StreamResource.chunkSize))
                data.append(try await library.read(id, range: offset..<end))
                try Task.checkCancellation()
                offset = end
            }
            let decoded = try await PhotoEditProcessor.shared.decode(data)
            data = Data()
            let rendered = try await PhotoEditProcessor.shared.preview(decoded, adjustments: adjustments)
            try Task.checkCancellation()
            guard library.isUnlocked, phase == .active else { return }
            original = decoded
            preview = rendered
        } catch {
            if !Task.isCancelled && library.isUnlocked { failure = error.localizedDescription }
        }
    }

    private func refresh() {
        renderTask?.cancel()
        guard let original else { return }
        rendering = true
        let selected = adjustments
        renderTask = Task {
            defer { if !Task.isCancelled { rendering = false } }
            do {
                let result = try await PhotoEditProcessor.shared.preview(original, adjustments: selected)
                guard !Task.isCancelled, library.isUnlocked, phase == .active else { return }
                preview = result
            } catch {
                if !Task.isCancelled && library.isUnlocked { failure = error.localizedDescription }
            }
        }
    }

    private func save() {
        guard let original, !saving, !rendering, library.isUnlocked, phase == .active else { return }
        saving = true
        let selected = adjustments
        saveTask = Task {
            defer { saving = false }
            do {
                let source = try await PhotoEditProcessor.shared.savedCopy(original, adjustments: selected,
                                                                            reservation: library.reserveImport())
                try Task.checkCancellation()
                guard library.isUnlocked, phase == .active else { return }
                let folder = library.folders.keys.sorted().first { library.folders[$0]?.contains(id) == true }
                try await library.importMedia([source], to: folder)
                guard !Task.isCancelled, library.isUnlocked else { return }
                onSave()
                close()
            } catch {
                if !Task.isCancelled && library.isUnlocked { failure = error.localizedDescription }
            }
        }
    }

    private func clear() {
        renderTask?.cancel()
        saveTask?.cancel()
        original = nil
        preview = nil
    }

    private func close() { clear(); dismiss() }
}
