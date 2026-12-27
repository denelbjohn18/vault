import Photos
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct MediaPicker: UIViewControllerRepresentable {
    let limit: Int
    let finish: ([NSItemProvider]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .any(of: [.images, .videos])
        configuration.preferredAssetRepresentationMode = .current
        configuration.selection = .ordered
        configuration.selectionLimit = limit
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: PHPickerViewController, context: Context) {}

    @MainActor final class Coordinator: PHPickerViewControllerDelegate {
        let finish: ([NSItemProvider]) -> Void

        init(finish: @escaping ([NSItemProvider]) -> Void) { self.finish = finish }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            finish(results.map(\.itemProvider))
        }
    }
}

enum MediaSelection {
    case photos([NSItemProvider])
    case files([URL])

    @MainActor func prepare(limit: Int, reservation: ImportReservation? = nil) async throws -> [MediaSource] {
        try Task.checkCancellation()
        switch self {
        case .photos(let providers):
            guard !providers.isEmpty else { return [] }
            guard providers.count <= limit
            else { throw StoreError.tooLarge }
            let staging = try await Self.photoStaging(reservation)
            var sources = [MediaSource]()
            for provider in providers {
                try Task.checkCancellation()
                let source = try await Self.load(provider, into: staging)
                try Task.checkCancellation()
                sources.append(source)
            }
            return sources
        case .files(let urls):
            guard !urls.isEmpty else { return [] }
            guard urls.count <= limit else { throw StoreError.tooLarge }
            return try await Self.prepareFiles(urls, reservation: reservation)
        }
    }

    @concurrent private static func photoStaging(_ reservation: ImportReservation?) async throws -> MediaStaging {
        try MediaStaging(reservation: reservation)
    }

    @concurrent private static func prepareFiles(_ urls: [URL], reservation: ImportReservation?) async throws -> [MediaSource] {
        let staging = try MediaStaging(reservation: reservation)
        var sources: [MediaSource] = []
        for url in urls {
            try Task.checkCancellation()
            sources.append(try await staging.copyFile(url))
        }
        return sources
    }

    @MainActor private static func isLive(_ provider: NSItemProvider) -> Bool {
        provider.canLoadObject(ofClass: PHLivePhoto.self) ||
            provider.hasItemConformingToTypeIdentifier(UTType.livePhoto.identifier)
    }

    @MainActor private static func load(_ provider: NSItemProvider, into staging: MediaStaging) async throws -> MediaSource {
        if isLive(provider) {
            return try await LivePhotoImport.load(provider, into: staging)
        }
        let types = provider.registeredTypeIdentifiers.compactMap { UTType($0) }
        let movie = types.first { $0.conforms(to: .movie) }
        let image = types.first { !$0.conforms(to: .livePhoto) && $0.conforms(to: .image) }
        guard let type = (movie ?? image)?.identifier else { throw StoreError.unavailable }
        let name = provider.suggestedName
        // A provider may never call back after cancellation. Release the batch without waiting for it.
        let (stream, reply) = AsyncThrowingStream<MediaSource, Error>.makeStream()
        let cancellation = Progress(totalUnitCount: 1)
        let progress = provider.loadFileRepresentation(forTypeIdentifier: type) { [weak staging] url, error in
            guard let url, error == nil, let staging else {
                reply.finish(throwing: error ?? StoreError.unavailable)
                return
            }
            do {
                // Photos deletes this URL when its background completion handler returns.
                let source = try staging.copy(url, name: name, typeIdentifier: type) {
                    if cancellation.isCancelled { throw CancellationError() }
                }
                reply.yield(source)
                reply.finish()
            } catch {
                reply.finish(throwing: error)
            }
        }
        defer {
            withExtendedLifetime(staging) {}
            if Task.isCancelled {
                cancellation.cancel()
                progress.cancel()
            }
        }
        for try await source in stream { return source }
        throw CancellationError()
    }
}
