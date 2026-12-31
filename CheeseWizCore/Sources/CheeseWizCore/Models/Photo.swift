import Foundation
import SwiftData

/// A photo as lists and grids need it: its details and a thumbnail. The full-size image is
/// a `PhotoOriginal`, so that showing a grid never loads one.
@Model
public final class Photo: Removable {
    public private(set) var recordIdentifier: UUID = UnsetValue.identifier
    public private(set) var createdDate: Date = UnsetValue.date

    public var caption: String = ""
    public internal(set) var takenOn: Date?
    public internal(set) var latitude: Double?
    public internal(set) var longitude: Double?
    public internal(set) var placeName: String?
    /// Kept in the record itself, not in external storage, so it arrives with the row.
    public internal(set) var thumbnail: Data?

    // What a starter photo's license asks the app to state. Nil on the reader's photos.
    public internal(set) var credit: String?
    public internal(set) var license: String?
    public internal(set) var licenseURL: URL?
    public internal(set) var changesMade: String?
    public internal(set) var sourceURL: URL?

    /// Set at seeding and never changed; nil on a photo the reader added.
    private(set) var starterKey: String?

    /// Set once, by `attach`.
    @Relationship(deleteRule: .cascade, inverse: \PhotoOriginal.photo)
    public private(set) var original: PhotoOriginal?

    // The owner is exactly one of these four. `assign(to:)` is the only place that sets them.
    public private(set) var cheese: Cheese?
    public private(set) var recipe: Recipe?
    public private(set) var tasting: Tasting?
    public private(set) var journalEntry: JournalEntry?

    init(recordIdentifier: UUID = UUID(), createdDate: Date = .now) {
        self.recordIdentifier = recordIdentifier
        self.createdDate = createdDate
    }

    /// A starter photo. Its key has to be a photo's.
    convenience init(
        starterKey: StarterKey,
        recordIdentifier: UUID = UUID(),
        createdDate: Date = .now
    ) throws {
        try starterKey.require(kind: StarterKey.photoKind)
        self.init(recordIdentifier: recordIdentifier, createdDate: createdDate)
        self.starterKey = starterKey.text
    }

    /// Gives the photo its full-size image. A second one is refused: putting it in the
    /// first one's place would leave the first in the store with no photo to go with.
    /// So is one that another photo has, which would leave that photo without.
    func attach(_ newOriginal: PhotoOriginal) throws {
        guard original == nil else { throw PhotoError.alreadyHasOriginal }
        guard newOriginal.photo == nil else { throw PhotoError.originalBelongsToAnotherPhoto }
        original = newOriginal
    }

    /// The record this photo belongs to, or nil for one whose owner has not yet arrived
    /// from another device.
    var owner: PhotoOwner? {
        if let cheese { return .cheese(cheese) }
        if let recipe { return .recipe(recipe) }
        if let tasting { return .tasting(tasting) }
        if let journalEntry { return .journalEntry(journalEntry) }
        return nil
    }

    /// Gives the photo to this owner and takes it from any other, so it never has two.
    func assign(to newOwner: PhotoOwner) {
        cheese = nil
        recipe = nil
        tasting = nil
        journalEntry = nil
        switch newOwner {
        case .cheese(let cheese): self.cheese = cheese
        case .recipe(let recipe): self.recipe = recipe
        case .tasting(let tasting): self.tasting = tasting
        case .journalEntry(let journalEntry): self.journalEntry = journalEntry
        }
    }
}

enum PhotoError: Error {
    case alreadyHasOriginal
    case originalBelongsToAnotherPhoto
}

extension Photo {
    /// Whether the photo was destroyed, by itself or with what it was on. To read anything
    /// else of it can then end the app. Until the change is saved the record says that it is
    /// deleted, and from then on it belongs to no context.
    public var isDestroyed: Bool { modelContext == nil || isDeleted }

    /// The page whose gallery holds this photo: its own cheese or recipe, or the cheese
    /// its tasting or journal entry belongs to. Nil while the tasting, the entry or its
    /// batch is not there to show, or the link to it has not arrived.
    var page: Page? {
        switch owner {
        case .cheese(let cheese): return .cheese(cheese)
        case .recipe(let recipe): return .recipe(recipe)
        case .tasting(let tasting):
            return tasting.isPresent ? tasting.cheese.map(Page.cheese) : nil
        case .journalEntry(let entry):
            return entry.isPresent ? entry.cheese.map(Page.cheese) : nil
        case nil: return nil
        }
    }
}

extension Photo {
    /// Whether a cheese's gallery holds this photo. Asked of the photo, it takes a step
    /// or two up to the page; asked of the cheese, it would mean going through every
    /// tasting, batch and journal entry.
    func isInGallery(of cheese: Cheese) -> Bool {
        if case .cheese(let page) = page { page === cheese } else { false }
    }

    func isInGallery(of recipe: Recipe) -> Bool {
        if case .recipe(let page) = page { page === recipe } else { false }
    }
}

/// The two kinds of record that are pages of the book.
enum Page {
    case cheese(Cheese)
    case recipe(Recipe)
}

/// The four kinds of record a photo can belong to.
public enum PhotoOwner {
    case cheese(Cheese)
    case recipe(Recipe)
    case tasting(Tasting)
    case journalEntry(JournalEntry)
}
