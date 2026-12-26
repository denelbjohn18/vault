import Foundation
import ImageIO

/// Optional information read from the original while the vault is open. Nothing is persisted.
struct PhotoDetails: Sendable, Equatable {
    let pixelWidth: Int?
    let pixelHeight: Int?
    let capturedAt: Date?
    let camera: String?

    static let maximumReadLength: UInt64 = 32 * 1024 * 1024

    @MainActor
    static func load(library: SampleLibrary, id: Int) async -> PhotoDetails? {
        guard library.isUnlocked, !Task.isCancelled,
              library.media[id]?.isImage != false,
              !library.unavailable.contains(id),
              let length = library.lengths[id], length > 0, length <= maximumReadLength else { return nil }
        var data = Data()
        data.reserveCapacity(Int(length))
        var offset: UInt64 = 0
        while offset < length {
            let end = min(length, offset + UInt64(StreamResource.chunkSize))
            guard library.isUnlocked, !Task.isCancelled,
                  let chunk = try? await library.read(id, range: offset..<end),
                  chunk.count == Int(end - offset),
                  library.isUnlocked, !Task.isCancelled else { return nil }
            data.append(chunk)
            offset = end
        }
        let result = decode(data)
        guard library.isUnlocked, !Task.isCancelled else { return nil }
        return result
    }

    static func decode(_ data: Data) -> PhotoDetails? {
        guard !data.isEmpty, data.count <= maximumReadLength,
              let source = CGImageSourceCreateWithData(data as CFData,
                [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return nil }
        var width = positiveInteger(properties[kCGImagePropertyPixelWidth])
        var height = positiveInteger(properties[kCGImagePropertyPixelHeight])
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        if (5...8).contains(orientation) { swap(&width, &height) }
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let capturedAt = captureDate(exif?[kCGImagePropertyExifDateTimeOriginal] as? String,
                                     offset: exif?["OffsetTimeOriginal" as CFString] as? String)
        let model = clean(tiff?[kCGImagePropertyTIFFModel] as? String)
        let make = clean(tiff?[kCGImagePropertyTIFFMake] as? String)
        let camera: String?
        if let model, let make, !model.localizedCaseInsensitiveContains(make) {
            camera = make + " " + model
        } else {
            camera = model ?? make
        }
        guard width != nil || height != nil || capturedAt != nil || camera != nil else { return nil }
        return PhotoDetails(pixelWidth: width, pixelHeight: height, capturedAt: capturedAt, camera: camera)
    }

    private static func positiveInteger(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, number.intValue > 0 else { return nil }
        return number.intValue
    }

    private static func clean(_ value: String?) -> String? {
        guard let value else { return nil }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 120,
              text.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        return text
    }

    private static func captureDate(_ value: String?, offset: String?) -> Date? {
        guard let value, value.range(of: #"^\d{4}:\d{2}:\d{2} \d{2}:\d{2}:\d{2}$"#,
                                     options: .regularExpression) != nil else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.isLenient = false
        // EXIF often omits a zone. Preserve its wall-clock time in the current display zone.
        formatter.timeZone = .current
        if let offset, offset.range(of: #"^[+-]\d{2}:\d{2}$"#, options: .regularExpression) != nil {
            formatter.dateFormat = "yyyy:MM:dd HH:mm:ssXXXXX"
            return formatter.date(from: value + offset)
        }
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: value)
    }
}
