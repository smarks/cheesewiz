import Foundation

/// The starter cheeses and the values they are ticked with, as `StarterSet.json` lists
/// them. Each entry says which version of the file first held it, so that a later
/// version adds only what is new.
public struct StarterSet: Sendable {
    /// The version of the file. A book keeps a receipt for each version it has received.
    let version: Int
    let values: [StarterValue]
    let cheeses: [StarterCheese]

    /// The set that ships with the app.
    public static func bundled() throws -> StarterSet {
        try StarterSet(
            decoding: BundledFile.data(named: "StarterSet.json"),
            kinds: .bundled()
        )
    }

    init(decoding data: Data, kinds: AttributeKinds) throws {
        let file = try JSONDecoder().decode(File.self, from: data)
        guard file.version >= Self.firstVersion else {
            throw StarterSetError.versionOutOfRange(file.version)
        }
        var values: [StarterKey: StarterValue] = [:]
        self.values = try file.values.map { entry in
            let value = try StarterValue(entry, kinds: kinds)
            try Self.require(since: entry.since, of: entry.key, upTo: file.version)
            guard values.updateValue(value, forKey: entry.key) == nil else {
                throw StarterSetError.repeatedKey(entry.key.text)
            }
            return value
        }
        var cheeseKeys = Set<StarterKey>()
        cheeses = try file.cheeses.map { entry in
            let cheese = try StarterCheese(entry, values: values)
            try Self.require(since: entry.since, of: entry.key, upTo: file.version)
            guard cheeseKeys.insert(entry.key).inserted else {
                throw StarterSetError.repeatedKey(entry.key.text)
            }
            return cheese
        }
        version = file.version
    }

    /// The versions a book can hold a receipt for.
    var versions: ClosedRange<Int> { Self.firstVersion...version }

    private static let firstVersion = 1

    /// An entry dated outside the file's versions would never be seeded.
    static func require(since: Int, of key: StarterKey, upTo version: Int) throws {
        guard (firstVersion...version).contains(since) else {
            throw StarterSetError.sinceOutOfRange(key: key.text, since: since)
        }
    }

    fileprivate struct File: Decodable {
        let version: Int
        let values: [Value]
        let cheeses: [Cheese]

        struct Value: Decodable {
            let key: StarterKey
            let kind: String
            let name: String
            let latitude: Double?
            let longitude: Double?
            let spanMeters: Double?
            let since: Int
        }

        struct Cheese: Decodable {
            let key: StarterKey
            let name: String
            let about: String
            let values: [StarterKey]
            let since: Int
        }
    }
}

/// One starter attribute value.
struct StarterValue: Hashable, Sendable {
    let key: StarterKey
    let name: String
    /// Where the map pins it. Every region has one, and no value of another kind.
    let place: RegionPlace?
    let since: Int

    fileprivate init(_ entry: StarterSet.File.Value, kinds: AttributeKinds) throws {
        // A value's kind is the first part of its key; the file states it too, and the
        // two have to agree.
        guard entry.key.kind == entry.kind else {
            throw StarterSetError.kindDisagreesWithKey(key: entry.key.text, kind: entry.kind)
        }
        guard let kind = kinds.kind(forKey: entry.kind) else {
            throw StarterSetError.unknownKind(key: entry.key.text)
        }
        let numbers = [entry.latitude, entry.longitude, entry.spanMeters].compactMap { $0 }
        if kind.geocodes {
            // The map has nowhere to put a pin for a region without a place.
            guard numbers.count == 3 else {
                throw StarterSetError.placeMissing(key: entry.key.text)
            }
            guard let place = RegionPlace(stored: numbers[0], numbers[1], numbers[2]) else {
                throw StarterSetError.placeOutOfRange(key: entry.key.text)
            }
            self.place = place
        } else {
            // The rule `Book.setPlace` keeps: a milk or a tag has no place.
            guard numbers.isEmpty else {
                throw StarterSetError.placeOnKindWithoutPlaces(key: entry.key.text)
            }
            place = nil
        }
        key = entry.key
        name = entry.name
        since = entry.since
    }
}

/// One starter cheese, as the file describes it.
public struct StarterCheese: Identifiable, Hashable, Sendable {
    let key: StarterKey
    public let name: String
    let about: String
    /// The values the cheese is ticked with, each whole, so that a cheese can be seeded
    /// without the file it came from.
    let values: [StarterValue]
    let since: Int

    public var id: String { key.text }

    fileprivate init(
        _ entry: StarterSet.File.Cheese,
        values known: [StarterKey: StarterValue]
    ) throws {
        try entry.key.require(kind: StarterKey.cheeseKind)
        var seen = Set<StarterKey>()
        values = try entry.values.map { valueKey in
            guard let value = known[valueKey] else {
                throw StarterSetError.unknownValue(cheese: entry.key.text, value: valueKey.text)
            }
            guard seen.insert(valueKey).inserted else {
                throw StarterSetError.repeatedValue(cheese: entry.key.text, value: valueKey.text)
            }
            return value
        }
        key = entry.key
        name = entry.name
        about = entry.about
        since = entry.since
    }
}

public enum StarterSetError: Error, Equatable {
    case versionOutOfRange(Int)
    /// The entry says it was added in a version the file has not reached, or in none.
    case sinceOutOfRange(key: String, since: Int)
    case repeatedKey(String)
    case kindDisagreesWithKey(key: String, kind: String)
    /// The value is of a kind that the attribute kinds file does not list.
    case unknownKind(key: String)
    /// A value of a kind the map pins has to come with its place.
    case placeMissing(key: String)
    /// The numbers are not a place a map can show.
    case placeOutOfRange(key: String)
    /// A value of a kind the map does not pin, a milk or a tag, has no place.
    case placeOnKindWithoutPlaces(key: String)
    /// The cheese is ticked with a value the file does not list.
    case unknownValue(cheese: String, value: String)
    case repeatedValue(cheese: String, value: String)
    /// The photo is of a cheese the starter set does not list.
    case unknownCheese(photo: String, cheese: String)
}
