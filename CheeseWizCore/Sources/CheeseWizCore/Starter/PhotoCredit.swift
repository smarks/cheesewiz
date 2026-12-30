import CoreGraphics
import Foundation
import ImageIO

/// What the app has to say of one starter photo: whose it is, under which license, where it
/// came from and what was changed.
public struct PhotoCredit: Identifiable, Hashable, Sendable {
    public let id: String
    /// The name of the cheese in the photo.
    public let cheese: String
    public let caption: String
    public let author: String
    public let license: String
    public let licenseLink: URL
    public let source: URL
    public let changes: String
    private let file: String

    /// The credits of all the photos that ship with the app, by the names of their cheeses.
    /// They are owed whether or not the reader has kept the photos.
    public static func bundled() throws -> [PhotoCredit] {
        let content = try StarterContent(set: .bundled(), photos: .bundled())
        return content.set.cheeses
            .map { (foldedName: NameFolding.fold($0.name), cheese: $0) }
            .sorted { ($0.foldedName, $0.cheese.id) < ($1.foldedName, $1.cheese.id) }
            .flatMap { _, cheese in
                content.photos(of: cheese).map { PhotoCredit($0, cheese: cheese.name) }
            }
    }

    private init(_ photo: StarterPhoto, cheese: String) {
        id = photo.key.text
        self.cheese = cheese
        caption = photo.caption
        author = photo.author
        license = photo.license
        licenseLink = photo.licenseLink
        source = photo.sourceURL
        changes = photo.changes
        file = photo.file
    }

    /// The photo, reduced to this many pixels on its longer side.
    public func picture(longestSide: Int) throws -> CGImage {
        let data = try BundledFile.data(named: file)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let picture = PhotoRendering.decoded(
                source, at: 0, longestSide: longestSide, turnedUpright: true
            )
        else { throw PhotoImportError.damaged }
        return picture
    }
}
