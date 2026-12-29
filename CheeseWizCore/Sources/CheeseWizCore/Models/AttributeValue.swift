import Foundation
import SwiftData

/// One entry in an attribute's list, such as Cow under Milk, or one tag.
///
/// Whether the value is deleted is not stored here; the latest `Removal` naming it says.
@Model
public final class AttributeValue: Foldable {
    public private(set) var recordIdentifier: UUID = UnsetValue.identifier
    public private(set) var createdDate: Date = UnsetValue.date

    /// The key of this value's kind in the attribute kinds file, such as `milk` or `tag`.
    /// A later version of the app may write a kind this one does not know.
    public private(set) var kindKey: String = ""
    public private(set) var name: String = ""

    /// Where the map pins a region. Nil on other kinds, and on a region that the place
    /// lookup did not find.
    public internal(set) var latitude: Double?
    public internal(set) var longitude: Double?
    /// The side, in meters, of the square that holds the region. The map frames that
    /// square, so a region wider than it is tall is not cropped.
    public internal(set) var spanMeters: Double?

    /// Set at seeding and never changed; nil on a value the reader made.
    private(set) var starterKey: String?
    /// The identifier of the value this duplicate was folded into. A plain value, not a
    /// relationship, so it can be read before the keeper has arrived from another device.
    var mergedIntoIdentifier: UUID?

    /// The other side of `Cheese.attributeValues`, where the links are made. Every linked
    /// cheese, whatever the removals say of it; a screen asks a `BookSnapshot`.
    private(set) var cheeses: [Cheese]? = []

    init(
        kindKey: String,
        name: String,
        recordIdentifier: UUID = UUID(),
        createdDate: Date = .now
    ) {
        self.recordIdentifier = recordIdentifier
        self.createdDate = createdDate
        self.kindKey = kindKey
        self.name = name
    }

    /// A starter value. Its kind is its key's, so the two cannot disagree.
    convenience init(
        starterKey: StarterKey,
        name: String,
        recordIdentifier: UUID = UUID(),
        createdDate: Date = .now
    ) throws {
        guard !StarterKey.kindsOfOtherRecords.contains(starterKey.kind) else {
            throw StarterKeyError.notAValueKind(starterKey.text)
        }
        self.init(
            kindKey: starterKey.kind,
            name: name,
            recordIdentifier: recordIdentifier,
            createdDate: createdDate
        )
        self.starterKey = starterKey.text
    }

    /// Values fold only within their kind: a tag is never a duplicate of a milk.
    func canFold(into other: AttributeValue) -> Bool {
        kindKey == other.kindKey
    }

    /// `name` folded. Two standing values of one kind with the same folded name are
    /// duplicates. Worked out, never stored.
    var foldedName: String { NameFolding.fold(name) }

    func rename(to newName: String) {
        name = newName
    }
}
