import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A photo made ready for a place on the page: turned upright, reduced to what paper can
/// show, and written anew as a JPEG. A PDF carries a JPEG as it is, so passing on the
/// original would also pass on its metadata, with the place where it was taken.
///
/// A file that was cut short is printed as far as it goes and gray below, since Image I/O
/// does not tell. Such a file has to be refused where it comes into the book.
struct PagePhoto {
    enum Content {
        case image(CGImage)
        /// An empty place, with a label that says so.
        case missing(StyledText?)
    }

    struct NotAnImage: Error {}

    let content: Content
    /// The size on the page, in points: the photo in its own proportions and its frame.
    let size: CGSize

    init(missing label: String, fitting box: CGSize, in style: PaperStyle) {
        size = Self.size(of: PageLayout.missingPhoto, fitting: box, in: style)
        let room = CGRect(origin: .zero, size: size)
            .insetBy(dx: PageLayout.missingPhotoPadding, dy: PageLayout.missingPhotoPadding)
        // A label that would be cut is set in smaller letters until all of it fits.
        var style = style
        var text = StyledText(label, as: .chip, in: style)
        while let label = text, label.part(from: 0, filling: room).length < label.length {
            style = style.withFonts(scaledBy: PageLayout.missingPhotoShrinking)
            text = StyledText(label.string, as: .chip, in: style)
        }
        content = .missing(text)
    }

    init(_ data: Data, fitting box: CGSize, in style: PaperStyle) throws {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let pixels = Self.uprightSize(of: source)
        else { throw NotAnImage() }
        size = Self.size(of: pixels, fitting: box, in: style)

        let longerSide = max(size.width, size.height) - 2 * style.shapes.photoFrame
        let inches = longerSide / PageLayout.pointsPerInch
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: inches * PageLayout.photoResolution,
        ]
        guard
            let reduced = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw NotAnImage() }
        content = .image(try Self.reencoded(reduced, in: style))
    }

    private static func size(
        of pixels: CGSize,
        fitting box: CGSize,
        in style: PaperStyle
    ) -> CGSize {
        let frame = 2 * style.shapes.photoFrame
        // A small photo is not enlarged past one pixel to a point.
        let scale = min(
            (box.width - frame) / pixels.width,
            (box.height - frame) / pixels.height,
            1
        )
        return CGSize(width: pixels.width * scale + frame, height: pixels.height * scale + frame)
    }

    /// The size in pixels once the photo is turned the way the camera was held.
    private static func uprightSize(of source: CGImageSource) -> CGSize? {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        guard let width = properties?[kCGImagePropertyPixelWidth] as? CGFloat,
            let height = properties?[kCGImagePropertyPixelHeight] as? CGFloat,
            width > 0, height > 0
        else { return nil }
        let orientation = (properties?[kCGImagePropertyOrientation] as? UInt32)
            .flatMap(CGImagePropertyOrientation.init)
        return switch orientation {
        case .left, .leftMirrored, .right, .rightMirrored: CGSize(width: height, height: width)
        default: CGSize(width: width, height: height)
        }
    }

    /// A JPEG has no transparency, so a photo that has some is laid on the paper.
    private static func reencoded(_ photo: CGImage, in style: PaperStyle) throws -> CGImage {
        let area = CGRect(x: 0, y: 0, width: photo.width, height: photo.height)
        let encoded = NSMutableData()
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil,
                width: photo.width,
                height: photo.height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ),
            let destination = CGImageDestinationCreateWithData(
                encoded,
                UTType.jpeg.identifier as CFString,
                1,
                nil
            )
        else { throw SharingError.outOfMemory }
        context.setFillColor(style.paper)
        context.fill(area)
        context.draw(photo, in: area)

        let options = [kCGImageDestinationLossyCompressionQuality: PageLayout.photoQuality]
        guard let flattened = context.makeImage() else { throw SharingError.outOfMemory }
        CGImageDestinationAddImage(destination, flattened, options as CFDictionary)
        guard CGImageDestinationFinalize(destination),
            let provider = CGDataProvider(data: encoded),
            let jpeg = CGImage(
                jpegDataProviderSource: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
            )
        else { throw SharingError.outOfMemory }
        return jpeg
    }
}
