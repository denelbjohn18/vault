import Photos
import UniformTypeIdentifiers
import os

enum LivePhotoImport {
    // PhotoKit streams parts of unknown length. Hold one bounded part in memory until it can be sealed.
    static let partLimit = 64 << 20

    @MainActor static func load(_ provider: NSItemProvider, into staging: MediaStaging) async throws -> MediaSource {
        let (stream, reply) = AsyncThrowingStream<PHLivePhoto, Error>.makeStream()
        let progress = provider.loadObject(ofClass: PHLivePhoto.self) { object, error in
            guard let photo = object as? PHLivePhoto, error == nil else {
                reply.finish(throwing: error ?? StoreError.unavailable)
                return
            }
            reply.yield(photo)
            reply.finish()
        }
        defer { if Task.isCancelled { progress.cancel() } }
        for try await photo in stream {
            defer { withExtendedLifetime(photo) {} }
            let resources = PHAssetResource.assetResources(for: photo)
            let pair = try indices(in: resources.map(\.type))
            let still = try await copy(resources[pair.still], into: staging)
            let motion = try await copy(resources[pair.motion], into: staging)
            return try still.paired(with: motion)
        }
        throw CancellationError()
    }

    // Never combine a still from one revision with motion from another.
    static func indices(in types: [PHAssetResourceType]) throws -> (still: Int, motion: Int) {
        for (photo, video) in [(PHAssetResourceType.photo, PHAssetResourceType.pairedVideo),
                               (.fullSizePhoto, .fullSizePairedVideo)] {
            if let still = types.firstIndex(of: photo), let motion = types.firstIndex(of: video) {
                guard still == types.lastIndex(of: photo), motion == types.lastIndex(of: video) else {
                    throw StoreError.unavailable
                }
                return (still, motion)
            }
        }
        throw StoreError.unavailable
    }

    @MainActor private static func copy(_ resource: PHAssetResource, into staging: MediaStaging) async throws -> MediaSource {
        try Task.checkCancellation()
        let name: String
        let size: Int?
#if compiler(>=6.4)
        if #available(iOS 27, *) {
            name = resource.filename ?? "Live Photo." + (resource.contentType.preferredFilenameExtension ?? "data")
            size = resource.dataSize
        } else {
            name = resource.originalFilename
            size = nil
        }
#else
        name = resource.originalFilename
        size = nil
#endif
        if let size, size > partLimit { throw StoreError.tooLarge }
        let metadata = MediaMetadata(name: name, typeIdentifier: resource.uniformTypeIdentifier)
        guard metadata.valid else { throw StoreError.unavailable }
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = false
        let manager = PHAssetResourceManager.default()
        let buffer = OSAllocatedUnfairLock(initialState: Data())
        let (stream, reply) = AsyncThrowingStream<Data, Error>.makeStream()
        let request = manager.requestData(for: resource, options: options) { @Sendable chunk in
            buffer.withLock { bytes in
                guard chunk.count <= partLimit - bytes.count else {
                    reply.finish(throwing: StoreError.tooLarge)
                    return
                }
                // PhotoKit only guarantees chunk memory during this callback.
                chunk.withUnsafeBytes { bytes.append(contentsOf: $0.bindMemory(to: UInt8.self)) }
            }
        } completionHandler: { @Sendable error in
            if let error {
                reply.finish(throwing: error)
                return
            }
            reply.yield(buffer.withLock { $0 })
            reply.finish()
        }
        defer { manager.cancelDataRequest(request) }
        for try await bytes in stream {
            guard !bytes.isEmpty else { throw StoreError.unavailable }
            if let size, size != bytes.count { throw StoreError.corrupt }
            return try await stage(bytes, metadata: metadata, into: staging)
        }
        throw CancellationError()
    }

    @concurrent private static func stage(_ bytes: Data, metadata: MediaMetadata, into staging: MediaStaging) async throws -> MediaSource {
        try Task.checkCancellation()
        return try staging.copy(.legacy(bytes), metadata: metadata)
    }
}
