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

    /// Where the map pins the value, when it has a place: all three of latitude,
    /// longitude and span, each within what a map can show. `Book.setPlace` is how the
    /// app changes it.
    public internal(set) var place: RegionPlace? {
        get {
            guard let latitude, let longitude, let spanMeters else { return nil }
            return RegionPlace(stored: latitude, longitude, spanMeters)
        }
        set {
            latitude = newValue?.latitude
            longitude = newValue?.longitude
            spanMeters = newValue?.spanMeters
        }
    }

    /// `name` folded. Two standing values of one kind with the same folded name are
    /// duplicates. Worked out, never stored.
    var foldedName: String { NameFolding.fold(name) }

    func rename(to newName: String) {
        name = newName
    }
}

/// Where a region is on the map: the point its pin stands on, and the side, in meters, of
/// the square around that point that holds the region.
public struct RegionPlace: Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double
    public let spanMeters: Double

    /// Refuses a point that is not on the globe, and a square with no side or with one
    /// longer than the way round the earth.
    public init(latitude: Double, longitude: Double, spanMeters: Double) throws {
        guard let place = RegionPlace(stored: latitude, longitude, spanMeters) else {
            throw BookError.placeOutOfRange
        }
        self = place
    }

    /// Nil for values no map can show, as a store written elsewhere might hold.
    init?(stored latitude: Double, _ longitude: Double, _ spanMeters: Double) {
        guard Self.latitudes.contains(latitude), Self.longitudes.contains(longitude),
            spanMeters > 0, spanMeters <= Self.longestSpanMeters
        else { return nil }
        self.latitude = latitude
        self.longitude = longitude
        self.spanMeters = spanMeters
    }

    private static let latitudes = -90.0...90.0
    private static let longitudes = -180.0...180.0
    /// The way round the earth at the equator.
    private static let longestSpanMeters = 40_075_017.0
}
