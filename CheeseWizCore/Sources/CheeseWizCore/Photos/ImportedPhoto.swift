import Foundation

/// What `PhotoImporter` makes of an image file. The caller writes it into a `Photo` and
/// its `PhotoOriginal`.
public struct ImportedPhoto: Equatable, Sendable {
    /// A HEIC file for the viewer and for export. It says when, with what and by whom the
    /// photo was taken, and nothing else: `StoredMetadata` has the list. So nothing made from
    /// it can give the place away, which is in `latitude` and `longitude` only.
    public let original: Data
    /// A small upright JPEG, light enough to be stored in the synced record itself.
    public let thumbnail: Data
    /// Exact when the file names a time zone. Older files hold only what the camera's clock
    /// read, which is taken as the time in the zone given to the importer.
    public let takenOn: Date?
    public let caption: String?
    /// Whoever the file names as its maker, several of them with commas between.
    public let credit: String?
    /// Degrees, negative south of the equator. Present only together with `longitude`.
    public let latitude: Double?
    /// Degrees, negative west of Greenwich. Present only together with `latitude`.
    public let longitude: Double?
}

/// Why a file could not be imported. The app has the words for each.
public enum PhotoImportError: Error, CaseIterable, Sendable {
    /// The file holds no bytes, as one can that has not finished downloading.
    case empty
    /// A file that this app cannot read as a picture: a PDF, a text, or a picture in a format
    /// that is not on its list, a BMP for one.
    case unsupportedKind
    /// The data of a camera's sensor, which has yet to be made into a picture. Exported as a
    /// JPEG by the camera's or any photo software, it can be imported.
    case raw
    /// A picture that breaks off early or cannot be decoded.
    case damaged
    /// Decoding it would take more memory than the importer allows itself.
    case tooLarge
    /// The picture was read, and the system could not draw it or write it out again.
    case conversionFailed
}
