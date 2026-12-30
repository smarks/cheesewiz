import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import UniformTypeIdentifiers

/// The full-size images, for the viewer and for export.
///
/// They are read one after another on a queue of their own: one decoded picture can take
/// tens of megabytes, and many HEIC pictures decoded at once in Swift's own tasks have been
/// seen never to return. Each is read by a context made for it and dropped with it, so that
/// no image stays in memory because it was looked at once.
public actor PhotoOriginals {
    private let queue = DispatchSerialQueue(label: "PhotoOriginals", qos: .userInitiated)
    private let container: ModelContainer

    public nonisolated var unownedExecutor: UnownedSerialExecutor {
        queue.asUnownedSerialExecutor()
    }

    public init(container: ModelContainer) {
        self.container = container
    }

    /// The picture of a photo, upright, reduced to fit and never enlarged.
    public func picture(of photo: UUID, longestSide: Int) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(try data(of: photo) as CFData, nil),
            let details = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = details[kCGImagePropertyPixelWidth] as? Int,
            let height = details[kCGImagePropertyPixelHeight] as? Int
        else { throw PhotoOriginalError.unreadable }
        let options: [CFString: Any] = [
            // Without this the file's embedded preview is used, whatever it shows.
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            // To ask for more than there is counts as an error in the system's log.
            kCGImageSourceThumbnailMaxPixelSize: min(longestSide, max(width, height)),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard
            let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw PhotoOriginalError.unreadable }
        return try drawn(picture)
    }

    /// The picture in a bitmap of its own. One that comes from a file is decoded again on the
    /// main thread when it is first shown, though it has been decoded here: a large HEIC held
    /// that thread for 160 to 190 ms.
    private func drawn(_ picture: CGImage) throws -> CGImage {
        guard let space = CGColorSpace(name: CGColorSpace.displayP3),
            let context = CGContext(
                data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8,
                bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                    | CGBitmapInfo.byteOrder32Little.rawValue
            )
        else { throw PhotoOriginalError.unreadable }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        guard let bitmap = context.makeImage() else { throw PhotoOriginalError.unreadable }
        return bitmap
    }

    /// Writes the image as it is stored to a file in a folder, and gives the name the ending
    /// of its kind. Beside the picture the file tells of the license, for a photo with one.
    public func write(
        _ photo: UUID, named name: String, license: PhotoLicense? = nil, into folder: URL
    ) throws -> URL {
        let data = try data(of: photo)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }),
            let pathExtension = type.preferredFilenameExtension
        else { throw PhotoOriginalError.unreadable }
        let file = folder.appending(path: "\(name).\(pathExtension)")
        try (license?.written(into: source) ?? data).write(to: file, options: .withoutOverwriting)
        return file
    }

    private func data(of photo: UUID) throws -> Data {
        // The reader may have gone on to other photos while this one waited its turn.
        try Task.checkCancellation()
        var request = FetchDescriptor<PhotoOriginal>(
            predicate: #Predicate { $0.photo?.recordIdentifier == photo }
        )
        request.fetchLimit = 1
        let original = try ModelContext(container).fetch(request).first
        guard let data = original?.imageData else { throw PhotoOriginalError.missing }
        return data
    }
}

public enum PhotoOriginalError: Error {
    /// The photo has no full-size image here: it came without one, or it has not arrived yet
    /// from another device.
    case missing
    case unreadable
}
