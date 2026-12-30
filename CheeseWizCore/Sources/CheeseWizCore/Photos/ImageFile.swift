import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// An image file that has been opened and checked, with nothing decoded yet.
struct ImageFile {
    let width: Int
    let height: Int
    /// What ImageIO reads out of the fields of the picture that is shown: as numbers, and as
    /// the text of XMP. The first names no time zone but Exif's and takes a missing side of
    /// the globe for north or east; the second is awkward for numbers.
    let properties: [CFString: Any]
    let metadata: CGImageMetadata
    private let type: UTType
    private let source: CGImageSource
    private let index: Int
    private let longestSide: Int
    /// What the longer side is held to in decoding: `longestSide`, or less to save memory.
    private(set) var decodedSide: Int

    /// - Parameters:
    ///   - longestSide: the longest side that the picture and its gain map may have.
    ///   - largestPeakByteCount: the most memory that getting it there may take.
    init(
        _ data: Data, longestSide: Int, largestPeakByteCount: Int
    ) throws(PhotoImportError) {
        guard !data.isEmpty else { throw .empty }
        // A slice keeps counting from where it was cut.
        let data = data.startIndex == 0 ? data : Data(data)
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options),
            let identifier = CGImageSourceGetType(source),
            let type = UTType(identifier as String)
        else { throw .unsupportedKind }
        // Developing it takes over a gigabyte for 12 megapixels.
        if type.conforms(to: .rawImage) { throw .raw }
        if type == .tiff {
            // BigTIFF, which has 43 where a TIFF has 42, is laid out differently. It is meant for
            // files of over four gigabytes.
            if data.dropFirst(2).prefix(2).contains(43) { throw .unsupportedKind }
            // Some RAW files pass for a TIFF whose picture is the small preview they begin with.
            let isPreview = data.withUnsafeBytes {
                TIFFDirectory(FileBytes($0))?.showsPreview ?? false
            }
            if isPreview { throw .raw }
        }
        guard Self.isHEIF(type) || [.jpeg, .png, .tiff, .webP, .gif].contains(type)
        else { throw .unsupportedKind }
        let index = CGImageSourceGetPrimaryImageIndex(source)
        guard
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil)
                as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int, width > 0,
            let height = properties[kCGImagePropertyPixelHeight] as? Int, height > 0
        else { throw .damaged }

        self.source = source
        self.type = type
        self.width = width
        self.height = height
        self.index = index
        self.properties = properties
        self.longestSide = longestSide
        decodedSide = longestSide
        metadata = CGImageSourceCopyMetadataAtIndex(source, index, nil)
            ?? CGImageMetadataCreateMutable()

        guard !Self.isHEIF(type) || max(width, height) <= Self.longestHEIFSide
        else { throw .tooLarge }
        if isHalvedInReading, divisorInReading < largestDivisor,
            peakByteCount > Double(largestPeakByteCount)
        {
            // Halved once more it takes about a quarter of the memory. It is asked for a pixel
            // short of that half, since a PNG or TIFF is not halved to the very size asked for.
            decodedSide = max(width, height) / (divisorInReading * 2) - 1
        }
        guard peakByteCount <= Double(largestPeakByteCount) else { throw .tooLarge }
        guard ImageFileCompleteness.isWhole(data, type: type) else { throw .damaged }
    }

    /// Apple's scaler never returns from a HEIC that falsely declares a height of 32,832 or
    /// more, and the process cannot be ended while it waits. No camera comes near this.
    private static let longestHEIFSide = 20_000

    /// HEIC, HEIF and AVIF. Beside the formats named above, these are the ones of which it can
    /// be told whether a file is all there. ImageIO opens others, and shows half a BMP as if it
    /// were a whole one. It opens a PDF, too.
    private static func isHEIF(_ type: UTType) -> Bool {
        UTType("public.heif-standard").map(type.conforms) ?? false
    }

    // MARK: Memory

    /// Whether ImageIO halves the picture while it reads it, as often as leaves more than was
    /// asked for. Pictures in the other formats are first decoded as they are; so can an AVIF
    /// be that is not divided into tiles.
    private var isHalvedInReading: Bool {
        let png = properties[kCGImagePropertyPNGDictionary] as? [CFString: Any]
        let isInterlaced = png?[kCGImagePropertyPNGInterlaceType] as? Int == 1
        return [.jpeg, .heic, .heif, .tiff].contains(type) || type == .png && !isInterlaced
    }

    /// No JPEG is read at less than an eighth of its size, however little of it is asked for.
    private var largestDivisor: Int { type == .jpeg ? 8 : .max }

    private var divisorInReading: Int {
        var divisor = 1
        while divisor < largestDivisor, max(width, height) / (divisor * 2) > decodedSide {
            divisor *= 2
        }
        return divisor
    }

    /// About how much memory it takes at its peak to reduce the picture and store it again,
    /// not counting the file. The numbers were measured on a Mac.
    private var peakByteCount: Double {
        let depth = properties[kCGImagePropertyDepth] as? Int ?? 8
        let isDeep = depth > 8 && type != .heic
        // Not `Int`, which the sides that a file declares can overflow.
        let pixels = Double(width) * Double(height)
        let share = min(1, Double(decodedSide) / Double(max(width, height)))
        let byteCountOfReducedPixel = isDeep ? 12.0 : type == .jpeg ? 6 : 4
        return pixels / pow(Double(divisorInReading), 2) * (isDeep ? 12 : 8)
            + pixels * share * share * byteCountOfReducedPixel
            + (isHalvedInReading ? 0 : pixels * 8)
    }

    // MARK: The picture

    /// The picture as stored, not turned upright, reduced to fit and never enlarged.
    func decoded() throws(PhotoImportError) -> CGImage {
        guard
            let picture = PhotoRendering.decoded(
                source, at: index, longestSide: decodedSide, turnedUpright: false
            )
        else { throw .damaged }
        return picture
    }

    // MARK: The gain map

    /// Taken only when the file declares a size for it that the stored picture could have, since
    /// ImageIO decodes it whole.
    func gainMap() -> GainMap? {
        let contents = (CGImageSourceCopyProperties(source, nil) as? [CFString: Any])?[
            kCGImagePropertyFileContentsDictionary
        ] as? [CFString: Any]
        let picture = (contents?[kCGImagePropertyImages] as? [[CFString: Any]])?
            .first { $0[kCGImagePropertyImageIndex] as? Int == index }
        let layers = picture?[kCGImagePropertyAuxiliaryData] as? [[CFString: Any]] ?? []
        // The iPhone's own kind before the ISO standard's: a photo that has both needs only
        // one, and the first can be written in more places.
        for kind in [kCGImageAuxiliaryDataTypeHDRGainMap, kCGImageAuxiliaryDataTypeISOGainMap] {
            let layer = layers.first {
                $0[kCGImagePropertyAuxiliaryDataType] as? String == kind as String
            }
            if let layer,
                let width = layer[kCGImagePropertyWidth] as? Int, width <= longestSide,
                let height = layer[kCGImagePropertyHeight] as? Int, height <= longestSide,
                let info = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, index, kind)
                    as? [CFString: Any],
                let gainMap = GainMap(kind: kind, info: info, properties: properties)
            {
                return gainMap
            }
        }
        return nil
    }
}
