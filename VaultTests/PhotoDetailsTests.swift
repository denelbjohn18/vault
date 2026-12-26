import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Vault

struct PhotoDetailsTests {
    @Test func metadataUsesOriginalCaptureDateAndOrientedDimensions() throws {
        let data = try sample(properties: [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2020:02:03 04:05:06",
                "OffsetTimeOriginal" as CFString: "+00:00"
            ],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Sample",
                kCGImagePropertyTIFFModel: "Camera"
            ]
        ])
        let details = try #require(PhotoDetails.decode(data))
        #expect(details.pixelWidth == 8)
        #expect(details.pixelHeight == 12)
        #expect(details.camera == "Sample Camera")
        let date = try #require(details.capturedAt)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        #expect(components.year == 2020 && components.month == 2 && components.day == 3)
        #expect(components.hour == 4 && components.minute == 5 && components.second == 6)
    }

    @Test func missingMetadataDoesNotInventDateOrCamera() throws {
        let data = try sample(properties: [:])
        let details = try #require(PhotoDetails.decode(data))
        #expect(details.pixelWidth == 12 && details.pixelHeight == 8)
        #expect(details.capturedAt == nil && details.camera == nil)
        #expect(PhotoDetails.decode(Data("not an image".utf8)) == nil)
    }

    private func sample(properties: [CFString: Any]) throws -> Data {
        let context = try #require(CGContext(data: nil, width: 12, height: 8, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(gray: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 12, height: 8))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
