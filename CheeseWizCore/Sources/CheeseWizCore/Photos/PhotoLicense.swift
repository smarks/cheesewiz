import Foundation
import ImageIO

/// What the license of a photo asks to be told wherever the photo goes.
public struct PhotoLicense: Equatable, Sendable {
    public let author: String
    public let name: String
    public let address: URL?
    public let source: URL?
    /// How the picture differs from the one at the source.
    public let changes: String?
}

extension Photo {
    /// Nil for the reader's own, which go out as they are.
    public var licensed: PhotoLicense? {
        guard let credit, let license else { return nil }
        return PhotoLicense(
            author: credit, name: license, address: licenseURL, source: sourceURL,
            changes: changesMade
        )
    }
}

extension PhotoLicense {
    /// The same file with the license in the fields other programs look in: those of IPTC,
    /// written as XMP. The picture is copied as it is and not encoded again, which ImageIO
    /// can do for JPEG, HEIC, PNG and TIFF. The photos that have a license are all JPEGs.
    func written(into file: CGImageSource) throws -> Data {
        let creditLine = "\(author), \(name)"
        let fields: [(path: String, value: CFTypeRef?)] = [
            ("dc:creator", [author] as CFArray),
            ("dc:rights", creditLine as CFString),
            ("photoshop:Credit", creditLine as CFString),
            ("photoshop:Source", source?.absoluteString as CFString?),
            // IPTC has no field for what was changed. This one is for anything to be told.
            ("photoshop:Instructions", changes as CFString?),
            ("xmpRights:UsageTerms", name as CFString),
            ("xmpRights:WebStatement", address?.absoluteString as CFString?),
        ]
        let metadata = CGImageMetadataCreateMutable()
        var isWritten = CGImageMetadataRegisterNamespaceForPrefix(
            metadata, kCGImageMetadataNamespaceXMPRights, kCGImageMetadataPrefixXMPRights, nil
        )
        for case (let path, let value?) in fields {
            isWritten =
                CGImageMetadataSetValueWithPath(metadata, nil, path as CFString, value)
                && isWritten
        }
        let options: [CFString: Any] = [
            kCGImageDestinationMetadata: metadata,
            // Beside what the file says already.
            kCGImageDestinationMergeMetadata: true,
        ]
        let output = NSMutableData()
        guard isWritten, let type = CGImageSourceGetType(file),
            let destination = CGImageDestinationCreateWithData(output, type, 1, nil),
            CGImageDestinationCopyImageSource(destination, file, options as CFDictionary, nil)
        else { throw PhotoOriginalError.unreadable }
        return output as Data
    }
}
