import Foundation

/// The first directory of a TIFF file: the fields that describe its first picture, which is
/// the one ImageIO shows.
struct TIFFDirectory {
    private let bytes: FileBytes
    private let start: Int
    private let fieldCount: Int

    /// `nil` when the directory is not all there.
    init?(_ bytes: FileBytes) {
        var bytes = bytes
        bytes.isLittleEndian = bytes.text(at: 0, byteCount: 2) == "II"
        guard let start = bytes.integer(at: 4, byteCount: 4),
            let fieldCount = bytes.integer(at: start, byteCount: 2),
            start + 2 + fieldCount * 12 <= bytes.count
        else { return nil }
        self.bytes = bytes
        self.start = start
        self.fieldCount = fieldCount
    }

    /// Whether the picture is a smaller copy of another one in the file. The first of the flags
    /// in field 254 says so. It can also be left over from a file that this picture was taken
    /// out of, so there has to be another: in a directory that field 330 names, or the next one.
    var showsPreview: Bool {
        guard let flags = numbers(inField: 254)?.first, flags & 1 == 1 else { return false }
        let next = bytes.integer(at: start + 2 + fieldCount * 12, byteCount: 4) ?? 0
        return next != 0 || values(ofField: 330) != nil
    }

    /// Whether every part of the picture is there, and what its colors go by.
    var holdsItsPicture: Bool {
        // In strips, or in tiles.
        guard let starts = numbers(inField: 273) ?? numbers(inField: 324),
            let lengths = numbers(inField: 279) ?? numbers(inField: 325),
            starts.count == lengths.count,
            zip(starts, lengths).allSatisfy({ $0 + $1 <= bytes.count })
        else { return false }
        // The palette and the color profile, which often come last. Without them ImageIO shows
        // the picture in other colors, and says nothing.
        return [320, 34675].allSatisfy { tag in
            values(ofField: tag).map { $0.end <= bytes.count } ?? true
        }
    }

    private struct Values {
        let start: Int
        let count: Int
        let width: Int
        var end: Int { start + count * width }
    }

    /// Where the values of a field are, which can be past the end of a file that was cut short.
    /// `nil` when there is no such field. Of a field given twice, the first counts: a small file
    /// could have thousands that all name the same long stretch of it.
    private func values(ofField tag: Int) -> Values? {
        let fields = (0..<fieldCount).lazy.map { start + 2 + $0 * 12 }
        guard let field = fields.first(where: { bytes.integer(at: $0, byteCount: 2) == tag }),
            let type = bytes.integer(at: field + 2, byteCount: 2),
            let count = bytes.integer(at: field + 4, byteCount: 4),
            let elsewhere = bytes.integer(at: field + 8, byteCount: 4)
        else { return nil }
        // Short and long numbers. The others that matter here are single bytes.
        let width = type == 3 ? 2 : type == 4 ? 4 : 1
        // Values that fit sit in the field itself.
        return Values(
            start: count * width > 4 ? elsewhere : field + 8, count: count, width: width
        )
    }

    private func numbers(inField tag: Int) -> [Int]? {
        guard let values = values(ofField: tag), values.end <= bytes.count else { return nil }
        return (0..<values.count).compactMap {
            bytes.integer(at: values.start + $0 * values.width, byteCount: values.width)
        }
    }
}
