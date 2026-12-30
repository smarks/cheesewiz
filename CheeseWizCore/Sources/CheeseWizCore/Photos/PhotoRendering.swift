import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// What a picture with see-through parts is laid on, so that it reads the same on cream
/// paper and on a dark page.
enum PhotoBacking: CGFloat {
    case white = 1
    case black = 0

    /// `nil` when no part of the picture is see-through. An alpha channel alone proves
    /// nothing: every screenshot has one, and so do some HEIC photos once decoded.
    static func needed(by image: CGImage) throws(PhotoImportError) -> PhotoBacking? {
        if [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo) { return nil }
        let (width, height) = (image.width, image.height)
        guard
            let opacity = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
            )
        else { throw .conversionFailed }
        opacity.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let bytes = opacity.data else { throw .conversionFailed }
        // The first is full, and each is like the one before it.
        if bytes.load(as: UInt8.self) == 255, memcmp(bytes, bytes + 1, width * height - 1) == 0 {
            return nil
        }

        // A few pixels are enough to tell how bright it is on the whole.
        let side = 64
        let small = try PhotoRendering.context(
            width: side, height: side, like: image, alpha: .premultipliedLast
        )
        small.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let pixels = small.data else { throw .conversionFailed }
        var sums = [0.0, 0, 0, 0]
        for index in 0..<(small.bytesPerRow * side) {
            sums[index % 4] += Double(pixels.load(fromByteOffset: index, as: UInt8.self))
        }
        let brightness = 0.2126 * sums[0] + 0.7152 * sums[1] + 0.0722 * sums[2]
        // White suits most cutouts, and loses only a picture that is nearly white itself.
        return brightness > 0.8 * sums[3] ? .black : .white
    }
}

enum PhotoRendering {
    /// A picture out of a file, reduced to fit and never enlarged. `nil` when it cannot be
    /// decoded. ImageIO does not always say so: of a damaged HEIC or AVIF it can return a
    /// picture of the right size that has no pixels and draws as nothing.
    static func decoded(
        _ source: CGImageSource, at index: Int, longestSide: Int, turnedUpright: Bool
    ) -> CGImage? {
        let options: [CFString: Any] = [
            // Without this the file's embedded preview is used, whatever it shows.
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: turnedUpright,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
            kCGImageSourceShouldCache: false,
        ]
        let picture = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
        return picture?.dataProvider?.data == nil ? nil : picture
    }

    /// The picture laid on its backing, at 8 bits a channel, in Display P3 if its own colors go
    /// beyond sRGB. That also leaves behind the color profile it came with, which can be larger
    /// than the thumbnail it would be stored in, and has room for text.
    static func drawn(
        _ image: CGImage, on backing: PhotoBacking = .white
    ) throws(PhotoImportError) -> CGImage {
        let context = try context(
            width: image.width, height: image.height, like: image, alpha: .noneSkipLast
        )
        let area = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let level = backing.rawValue
        context.setFillColor(red: level, green: level, blue: level, alpha: 1)
        context.fill(area)
        context.draw(image, in: area)
        guard let result = context.makeImage() else { throw .conversionFailed }
        return result
    }

    /// The picture as HEIC, as faithfully as the system can write it. The iOS simulator, for
    /// one, writes neither an ISO gain map nor 10 bits a channel as it decodes them, and a photo
    /// that has lost its extra brightness is better than no photo.
    static func heic(
        _ image: CGImage, quality: Double, properties: [CFString: Any], gainMap: GainMap?
    ) throws(PhotoImportError) -> Data {
        // Only a profile that the system knows has a name.
        let image = image.colorSpace?.name == nil ? try drawn(image) : image
        for map in [gainMap, nil] {
            if let data = encoded(
                image, as: .heic, quality: quality, properties: properties, gainMap: map
            ) {
                return data
            }
        }
        guard
            let data = encoded(
                try drawn(image), as: .heic, quality: quality, properties: properties
            )
        else { throw .conversionFailed }
        return data
    }

    /// The picture in one of our own HEIC files as a JPEG, turned upright. ImageIO does the
    /// turning; other files it can leave as they are.
    static func thumbnail(
        of original: Data, longestSide: Int, quality: Double
    ) throws(PhotoImportError) -> Data {
        guard let source = CGImageSourceCreateWithData(original as CFData, nil),
            let small = decoded(source, at: 0, longestSide: longestSide, turnedUpright: true),
            let data = encoded(try drawn(small), as: .jpeg, quality: quality, properties: [:])
        else { throw .conversionFailed }
        return data
    }

    /// `nil` when the system cannot write this picture in this form.
    static func encoded(
        _ image: CGImage, as type: UTType, quality: Double, properties: [CFString: Any],
        gainMap: GainMap? = nil
    ) -> Data? {
        let output = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                output, type.identifier as CFString, 1, nil
            )
        else { return nil }
        var properties = properties
        properties[kCGImageDestinationLossyCompressionQuality] = quality
        if let notes = gainMap?.notes, !notes.isEmpty {
            properties[kCGImagePropertyMakerAppleDictionary] = notes
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        if let gainMap {
            CGImageDestinationAddAuxiliaryDataInfo(destination, gainMap.kind, gainMap.info)
        }
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }

    fileprivate static func context(
        width: Int, height: Int, like image: CGImage, alpha: CGImageAlphaInfo
    ) throws(PhotoImportError) -> CGContext {
        let isWide = image.colorSpace?.isWideGamutRGB == true
        guard let space = CGColorSpace(name: isWide ? CGColorSpace.displayP3 : CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: alpha.rawValue
            )
        else { throw .conversionFailed }
        return context
    }
}
