import Foundation

/// One kind of attribute a cheese page has: Category, Region, Rennet, Milk, Texture, and
/// the tags. The kinds are configuration, read from `AttributeKinds.json`; their values
/// are `AttributeValue` records. A new kind is a new entry in that file.
public struct AttributeKind: Decodable, Hashable, Identifiable, Sendable {
    /// How the reader gives a cheese its values of this kind.
    public enum Entry: String, Decodable, Sendable {
        /// Ticked in the picker.
        case picked
        /// Typed into a field on the page, as tags are.
        case typed
    }

    /// Stored in every value of this kind as its `kindKey`, so it must never change.
    public let key: String
    private let labelKey: String
    public let entry: Entry
    /// Whether adding a value looks the place up, so the map can pin it.
    public let geocodes: Bool

    public var id: String { key }

    /// The kind's name on the page, looked up in the app's String Catalog.
    public var label: LocalizedStringResource {
        LocalizedStringResource(String.LocalizationValue(labelKey))
    }
}

/// The attribute kinds, in the order a cheese page shows them.
public struct AttributeKinds: Sendable {
    public let all: [AttributeKind]

    /// The kinds that ship with the app.
    public static func bundled() throws -> AttributeKinds {
        let name = "AttributeKinds.json"
        guard let file = Bundle.module.url(forResource: name, withExtension: nil) else {
            throw AttributeKindsError.fileNotFound(name)
        }
        return try AttributeKinds(decoding: Data(contentsOf: file))
    }

    init(decoding data: Data) throws {
        all = try JSONDecoder().decode(File.self, from: data).kinds
        var seen = Set<String>()
        for kind in all {
            // A kind's key is the first part of its values' starter keys.
            guard StarterKey.isKind(kind.key) else {
                throw AttributeKindsError.malformedKey(kind.key)
            }
            guard !StarterKey.kindsOfOtherRecords.contains(kind.key) else {
                throw AttributeKindsError.reservedKey(kind.key)
            }
            guard seen.insert(kind.key).inserted else {
                throw AttributeKindsError.repeatedKey(kind.key)
            }
        }
    }

    /// Nil for a key this version of the app has no kind for: a later version may have
    /// written values of a kind added since.
    public func kind(forKey key: String) -> AttributeKind? {
        all.first { $0.key == key }
    }

    private struct File: Decodable {
        let kinds: [AttributeKind]
    }
}

public enum AttributeKindsError: Error, Equatable {
    case fileNotFound(String)
    case malformedKey(String)
    /// The key is the kind of a cheese's or a photo's starter key.
    case reservedKey(String)
    case repeatedKey(String)
}
