import Foundation
import SwiftData

/// One page of the book: a kind of cheese.
///
/// Whether the page is in Deleted is not stored here; the latest `Removal` naming it says.
@Model
public final class Cheese: Foldable {
    public private(set) var recordIdentifier: UUID = UnsetValue.identifier
    public private(set) var createdDate: Date = UnsetValue.date

    public private(set) var name: String = ""
    /// The Description field. Core Data keeps the word "description" for itself.
    public private(set) var about: String = ""
    /// When the name or the description last changed. Links to values, recipes and
    /// photos are not counted.
    public private(set) var modifiedDate: Date = UnsetValue.date

    /// Set at seeding and never changed; nil on a cheese the reader made.
    private(set) var starterKey: String?
    /// The identifier of the cheese this duplicate was folded into. A plain value, not a
    /// relationship, so it can be read before the keeper has arrived from another device.
    var mergedIntoIdentifier: UUID?

    /// The values and tags ticked on this page. Links are made from this side only.
    ///
    /// The relationships here are every linked record, whatever the removals say of it
    /// and whether or not it has arrived. A screen asks a `BookSnapshot`, which knows.
    @Relationship(deleteRule: .nullify, inverse: \AttributeValue.cheeses)
    var attributeValues: [AttributeValue]? = []

    @Relationship(deleteRule: .cascade, inverse: \Photo.cheese)
    private(set) var photos: [Photo]? = []

    /// The identifier of the page's default picture. A plain value, not a relationship:
    /// a relationship would write the photo's record as well, and two devices choosing
    /// at once would then disagree in two places.
    var defaultPhotoIdentifier: UUID?

    /// Links are made from this side only.
    @Relationship(deleteRule: .nullify, inverse: \Recipe.cheeses)
    var recipes: [Recipe]? = []

    @Relationship(deleteRule: .cascade, inverse: \Tasting.cheese)
    private(set) var tastings: [Tasting]? = []

    @Relationship(deleteRule: .cascade, inverse: \Batch.cheese)
    private(set) var batches: [Batch]? = []

    init(
        name: String,
        about: String = "",
        recordIdentifier: UUID = UUID(),
        createdDate: Date = .now
    ) {
        self.recordIdentifier = recordIdentifier
        self.createdDate = createdDate
        self.name = name
        self.about = about
        self.modifiedDate = createdDate
    }

    /// A starter cheese. Its key has to be a cheese's.
    convenience init(
        starterKey: StarterKey,
        name: String,
        about: String = "",
        recordIdentifier: UUID = UUID(),
        createdDate: Date = .now
    ) throws {
        try starterKey.require(kind: StarterKey.cheeseKind)
        self.init(
            name: name,
            about: about,
            recordIdentifier: recordIdentifier,
            createdDate: createdDate
        )
        self.starterKey = starterKey.text
    }

    /// Only copies of one starter cheese are duplicates; a cheese the reader made never
    /// folds, whatever a merged-into mark on it says.
    func canFold(into other: Cheese) -> Bool {
        starterKey != nil && starterKey == other.starterKey
    }

    /// `name` folded, which is what puts Époisses under E. Worked out, never stored.
    var foldedName: String { NameFolding.fold(name) }

    /// The photos of the page's gallery: its own, and those of its tastings and of its
    /// batches' journal entries. A tasting, batch or entry that is not there to show
    /// takes its photos with it. `Photo.page` says the same from the photo.
    var galleryPhotos: [Photo] {
        let ofTastings = (tastings ?? []).filter(\.isPresent).flatMap { $0.photos ?? [] }
        let ofJournals = (batches ?? []).filter(\.isPresent).flatMap { $0.journalEntries ?? [] }
            .filter(\.isPresent)
            .flatMap { $0.photos ?? [] }
        return (photos ?? []) + ofTastings + ofJournals
    }

    public func rename(to newName: String, at date: Date = .now) {
        change(\.name, to: newName, at: date)
    }

    public func changeAbout(to newAbout: String, at date: Date = .now) {
        change(\.about, to: newAbout, at: date)
    }

    private func change(
        _ field: ReferenceWritableKeyPath<Cheese, String>,
        to newValue: String,
        at date: Date
    ) {
        // A text field sets its value again without a change; that is not an edit.
        guard newValue != self[keyPath: field] else { return }
        self[keyPath: field] = newValue
        modifiedDate = date
    }
}
