import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Vault

struct PhotoEditorTests {
    private func imageData(orientation: Int = 1) throws -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = try #require(CGContext(data: nil, width: 6, height: 4, bitsPerComponent: 8,
                                             bytesPerRow: 24, space: colorSpace,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 3, height: 4))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 3, y: 0, width: 3, height: 4))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.tiff.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    @Test func sourceOrientationIsAppliedBeforeEditing() async throws {
        let data = try imageData(orientation: 6)
        let image = try await PhotoEditProcessor.shared.decode(data)
        #expect(image.width == 4 && image.height == 6)
        let rotated = try await PhotoEditProcessor.shared.preview(image, adjustments: .init(quarterTurns: 1))
        #expect(rotated.width == 6 && rotated.height == 4)
        let cropped = try await PhotoEditProcessor.shared.preview(image, adjustments: .init(square: true))
        #expect(cropped.width == 4 && cropped.height == 4)
    }

    @Test func rotateAfterFlipTurnsTheDisplayedPhotoClockwise() async throws {
        let processor = PhotoEditProcessor.shared
        let image = try await processor.decode(imageData())
        var edits = PhotoEditAdjustments(mirrored: true)
        let flipped = try await processor.preview(image, adjustments: edits)
        let expected = try await processor.preview(flipped, adjustments: .init(quarterTurns: 1))
        edits.rotateClockwise()
        let result = try await processor.preview(image, adjustments: edits)
        // Compare visible pixels, ignoring any row padding in the rendered buffers.
        func pixels(_ image: CGImage) throws -> Data {
            let bytes = try #require(image.dataProvider?.data) as Data
            let width = image.width * image.bitsPerPixel / 8
            var result = Data()
            for row in 0..<image.height {
                let offset = row * image.bytesPerRow
                result.append(bytes[offset..<(offset + width)])
            }
            return result
        }
        #expect(try pixels(result) == pixels(expected))
    }

    @Test func savedCopyKeepsResolutionAndDoesNotChangeOriginal() async throws {
        let data = try imageData()
        let image = try await PhotoEditProcessor.shared.decode(data)
        let source = try await PhotoEditProcessor.shared.savedCopy(image, adjustments: .init(quarterTurns: 1, mirrored: true))
        #expect(source.metadata.typeIdentifier == UTType.png.identifier)
        #expect(source.metadata.name == "Edited photo.png")
        #expect(source.length <= UInt64(PhotoEditProcessor.outputByteLimit))
        let bytes = try source.read(offset: 0, count: Int(source.length))
        let result = try await PhotoEditProcessor.shared.decode(bytes)
        #expect(result.width == 4 && result.height == 6)
        #expect(image.width == 6 && image.height == 4)
        let original = try await PhotoEditProcessor.shared.decode(data)
        #expect(original.width == 6 && original.height == 4)
    }

    @Test func invalidAndOversizedInputIsRejected() async throws {
        await #expect(throws: PhotoEditError.self) { try await PhotoEditProcessor.shared.decode(Data("invalid".utf8)) }
        await #expect(throws: PhotoEditError.self) {
            try await PhotoEditProcessor.shared.decode(Data(count: PhotoEditProcessor.byteLimit + 1))
        }
    }

    @Test func fullResolutionCopyThatExceedsThumbnailLimitIsRefused() async throws {
        // Independent RGB noise avoids a misleadingly tiny compressed solid-color fixture.
        let width = 2048, height = 1536
        var pixels = Data(count: width * height * 4)
        pixels.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
            var state: UInt32 = 0x9E3779B9
            for offset in stride(from: 0, to: buffer.count, by: 4) {
                state ^= state << 13
                state ^= state >> 17
                state ^= state << 5
                buffer[offset] = UInt8(truncatingIfNeeded: state)
                buffer[offset + 1] = UInt8(truncatingIfNeeded: state >> 8)
                buffer[offset + 2] = UInt8(truncatingIfNeeded: state >> 16)
                buffer[offset + 3] = 255
            }
        }
        let original = pixels
        let provider = try #require(CGDataProvider(data: pixels as CFData))
        let image = try #require(CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        await #expect(throws: PhotoEditError.outputTooLarge) {
            try await PhotoEditProcessor.shared.savedCopy(image, adjustments: .init(quarterTurns: 1))
        }
        #expect(pixels == original)
        #expect(image.width == width && image.height == height)
    }
}
