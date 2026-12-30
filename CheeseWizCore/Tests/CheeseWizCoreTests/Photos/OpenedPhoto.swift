import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import Testing

/// An image file as ImageIO reads it, for comparing what went in with what came out.
struct OpenedPhoto {
    let source: CGImageSource
    let properties: [CFString: Any]

    init(_ data: Data) throws {
        source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        properties = try #require(
            CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        )
    }

    var type: String? { CGImageSourceGetType(source) as String? }
    var width: Int? { properties[kCGImagePropertyPixelWidth] as? Int }
    var height: Int? { properties[kCGImagePropertyPixelHeight] as? Int }
    var orientation: Int? { properties[kCGImagePropertyOrientation] as? Int }

    func property(_ dictionary: CFString, _ key: CFString) -> Any? {
        (properties[dictionary] as? [CFString: Any])?[key]
    }

    /// What an iPhone writes beside the fields of the standard, by number.
    var makerNotes: [String: Any] {
        properties[kCGImagePropertyMakerAppleDictionary] as? [String: Any] ?? [:]
    }

    /// The names of all the fields that ImageIO finds, with the numbers of a list left out.
    var fieldNames: Set<String> {
        var names: Set<String> = []
        guard let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) else { return names }
        CGImageMetadataEnumerateTagsUsingBlock(metadata, nil, nil) { path, _ in
            names.insert(path as String)
            return true
        }
        return names
    }

    func hasLayer(_ kind: CFString) -> Bool {
        CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kind) != nil
    }

    /// All that the metadata of a layer says, by name, apart from what ImageIO notes for itself.
    /// Empty when there is no such layer.
    func numbers(ofLayer kind: CFString) -> [String: String] {
        let info = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kind) as? [CFString: Any]
        guard let metadata = info?[kCGImageAuxiliaryDataInfoMetadata] as CFTypeRef? else {
            return [:]
        }
        var numbers: [String: String] = [:]
        let options = [kCGImageMetadataEnumerateRecursively: true] as CFDictionary
        CGImageMetadataEnumerateTagsUsingBlock(
            metadata as! CGImageMetadata, nil, options
        ) { path, tag in
            let name = path as String
            if !name.hasPrefix("iio:"), let value = CGImageMetadataTagCopyValue(tag) as? String {
                numbers[name] = value
            }
            return true
        }
        return numbers
    }

    /// The average of a layer's pixels, one byte each, from 0 to 255.
    func level(ofLayer kind: CFString) throws -> Double {
        let info = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kind) as? [CFString: Any]
        let pixels = try #require(info?[kCGImageAuxiliaryDataInfoData] as? Data)
        let description = try #require(
            info?[kCGImageAuxiliaryDataInfoDataDescription] as? [String: Any]
        )
        #expect(description["PixelFormat"] as? OSType == kCVPixelFormatType_OneComponent8)
        let width = try #require(description["Width"] as? Int)
        let bytesPerRow = try #require(description["BytesPerRow"] as? Int)
        // A row can end in bytes that are no pixels.
        let rows = stride(from: pixels.startIndex, to: pixels.endIndex, by: bytesPerRow).map {
            pixels[$0...].prefix(width)
        }
        let sum = rows.joined().reduce(0) { $0 + Int($1) }
        return Double(sum) / Double(rows.count * width)
    }

    /// How many times brighter than white the photo gets on an HDR display.
    func headroom() throws -> Float {
        let options = [kCGImageSourceDecodeRequest: kCGImageSourceDecodeToHDR] as CFDictionary
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, options)).contentHeadroom
    }

    func image() throws -> CGImage {
        try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    /// Turned upright by ImageIO, so that the importer's own turning is not what checks it.
    private func upright() throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 400,
        ]
        return try #require(CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary))
    }

    /// Red, green, blue and opacity, from 0 to 1 in Display P3, at a point given as shares
    /// of the width and of the height, from the upper left.
    func color(across: Double, down: Double) throws -> [Double] {
        let image = try upright()
        let space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let context = try #require(
            CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        let (width, height) = (Double(image.width), Double(image.height))
        let origin = CGPoint(x: -(across * width).rounded(), y: -((1 - down) * height).rounded())
        context.draw(image, in: CGRect(origin: origin, size: CGSize(width: width, height: height)))
        let channels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        return (0..<4).map { Double(channels[$0]) / 255 }
    }

    /// The names of the colors of the four quarters, read like a page.
    func quarters() throws -> String {
        try [(0.25, 0.25), (0.75, 0.25), (0.25, 0.75), (0.75, 0.75)].map { across, down in
            let color = try color(across: across, down: down)
            switch color[..<3].map({ $0 > 0.6 }) {
            case [true, false, false]: return "R"
            case [false, true, false]: return "G"
            case [false, false, true]: return "B"
            case [true, true, false]: return "Y"
            default: return "?"
            }
        }.joined()
    }
}
