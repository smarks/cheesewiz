import Foundation
import UniformTypeIdentifiers

/// Whether an image file reaches the end it promises.
///
/// ImageIO does not say when a file was cut short: it decodes what is there, leaves the
/// rest gray or black, and reports success. So the file's own structure is followed here.
enum ImageFileCompleteness {
    static func isWhole(_ data: Data, type: UTType) -> Bool {
        data.withUnsafeBytes { buffer in
            let bytes = FileBytes(buffer)
            return switch type {
            case .jpeg: reachesItsEnd(jpeg: bytes)
            case .png: data.range(of: lastChunkOfPNG) != nil
            case .tiff: TIFFDirectory(bytes)?.holdsItsPicture ?? false
            // ImageIO does refuse these when they are cut short.
            case .webP, .gif: true
            default: holdsItsBoxes(heif: bytes)
            }
        }
    }

    /// The same in every file: no length, the name, no content and the checksum.
    private static let lastChunkOfPNG =
        Data([0, 0, 0, 0]) + Data("IEND".utf8) + Data([0xAE, 0x42, 0x60, 0x82])

    /// Goes from marker to marker up to the one that ends the picture. The lengths of segments
    /// are honored, so the end of a preview embedded in one is not taken for it.
    private static func reachesItsEnd(jpeg bytes: FileBytes) -> Bool {
        var position = 2
        while let marker = bytes.firstPosition(of: 0xFF, from: position),
            let code = bytes.integer(at: marker + 1, byteCount: 1)
        {
            switch code {
            case 0xD9: return true
            case 0xFF: position = marker + 1
            // An 0xFF in the picture data, or a restart marker: neither has a length.
            case 0x00, 0x01, 0xD0...0xD8: position = marker + 2
            default:
                // The length counts its own two bytes.
                guard let length = bytes.integer(at: marker + 2, byteCount: 2), length >= 2
                else { return false }
                position = marker + 2 + length
            }
        }
        return false
    }

    /// Loose bytes after the last box do no harm once the picture is there.
    private static func holdsItsBoxes(heif bytes: FileBytes) -> Bool {
        var position = 0
        var holdsPicture = false
        while let declared = bytes.integer(at: position, byteCount: 4),
            let type = bytes.text(at: position + 4, byteCount: 4)
        {
            let length =
                switch declared {
                case 0: bytes.count - position
                case 1: bytes.integer(at: position + 8, byteCount: 8) ?? 0
                default: declared
                }
            guard length >= 8, length <= bytes.count - position else {
                return holdsPicture && !["mdat", "meta"].contains(type)
            }
            if type == "mdat" { holdsPicture = true }
            position += length
        }
        return holdsPicture
    }
}
