import Foundation
import SwiftData

/// The full-size image of a photo. A model of its own so that fetching photos for a grid
/// or a list never loads it; only the viewer, export and PDF ask for one.
@Model
public final class PhotoOriginal: BookRecord {
    public private(set) var recordIdentifier: UUID = UnsetValue.identifier
    public private(set) var createdDate: Date = UnsetValue.date

    @Attribute(.externalStorage)
    public private(set) var imageData: Data?

    /// The other side of `Photo.original`.
    public private(set) var photo: Photo?

    init(imageData: Data, recordIdentifier: UUID = UUID(), createdDate: Date = .now) {
        self.recordIdentifier = recordIdentifier
        self.createdDate = createdDate
        self.imageData = imageData
    }
}
