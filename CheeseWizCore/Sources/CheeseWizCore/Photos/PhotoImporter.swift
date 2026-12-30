import CoreGraphics
import Foundation

/// Turns the bytes of an image file into what the book stores.
///
/// There is one way for every photo: its picture is decoded, reduced if it is large, and
/// written as a new file. Nothing of the old file is copied, so nothing private in it can come
/// along.
///
/// However many files are handed in at once, and to however many importers, they are read one
/// after another on a queue that all importers share. One picture can take hundreds of
/// megabytes while it is decoded. And Apple's software encoder, which the simulator uses, never
/// returns when every thread that Swift runs tasks on is waiting in it; the thread of this
/// queue is not one of those.
public actor PhotoImporter {
    public struct Settings: Sendable {
        /// The cap on the stored original, in pixels on its longer side.
        public var longestOriginalSide = 4096
        public var originalQuality = 0.8
        /// The grid cuts a square out of the middle, and three across on the widest iPhone is
        /// about 130 points, or 390 pixels, a side.
        public var shorterThumbnailSide = 512
        /// What a panorama is held to.
        public var longestThumbnailSide = 1024
        public var thumbnailQuality = 0.7
        /// The most memory that reducing a picture may take, going by an estimate. No file size
        /// gives it away: a PNG of two megabytes can take 700.
        public var largestPeakByteCount = 500_000_000

        public init() {}

        /// The longer side of a picture's thumbnail, at which the shorter one has the length
        /// asked for.
        func thumbnailSide(of file: ImageFile) -> Int {
            let (shorter, longer) = (min(file.width, file.height), max(file.width, file.height))
            let side = Double(shorterThumbnailSide) * Double(longer) / Double(shorter)
            return Int(min(side.rounded(), Double(longestThumbnailSide)))
        }
    }

    private static let queue = DispatchSerialQueue(label: "PhotoImporter", qos: .userInitiated)

    public nonisolated var unownedExecutor: UnownedSerialExecutor {
        Self.queue.asUnownedSerialExecutor()
    }

    private let settings: Settings

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    /// - Parameter timeZone: where the camera's clock is taken to have been set, for a file
    ///   that does not say.
    public func read(
        _ data: Data,
        timeZone: TimeZone = .current
    ) throws(PhotoImportError) -> ImportedPhoto {
        let file = try ImageFile(
            data, longestSide: settings.longestOriginalSide,
            largestPeakByteCount: settings.largestPeakByteCount
        )
        let details = PhotoDetails(of: file, timeZone: timeZone)
        let original = try original(from: file, details: details)
        return ImportedPhoto(
            original: original,
            thumbnail: try PhotoRendering.thumbnail(
                of: original, longestSide: settings.thumbnailSide(of: file),
                quality: settings.thumbnailQuality
            ),
            takenOn: details.takenOn,
            caption: details.caption,
            credit: details.credit,
            latitude: details.latitude,
            longitude: details.longitude
        )
    }

    private func original(
        from file: ImageFile, details: PhotoDetails
    ) throws(PhotoImportError) -> Data {
        var picture = try file.decoded()
        if let backing = try PhotoBacking.needed(by: picture) {
            picture = try PhotoRendering.drawn(picture, on: backing)
        }
        return try PhotoRendering.heic(
            picture, quality: settings.originalQuality,
            properties: StoredMetadata.properties(of: file, details: details),
            gainMap: file.gainMap()
        )
    }
}
