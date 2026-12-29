/// The fixed name of a piece of starter content, whether a cheese, an attribute value or
/// a photo: a kind, a dot and a name, as in `cheese.comte` and `milk.cow`. It is set at
/// seeding and never changes.
///
/// The kind is lowercase letters; the name is lowercase letters, digits and hyphens.
/// Neither can hold a dot or a slash, which is what lets a `RemovalTarget` join keys
/// with those marks and still read one way only.
struct StarterKey: Hashable, Sendable {
    let text: String

    init(_ text: String) throws {
        let parts = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, Self.isKind(parts[0]), Self.isName(parts[1]) else {
            throw StarterKeyError.malformed(text)
        }
        self.text = text
    }

    /// A key read back from a record, which was checked when the record was made. It is
    /// taken as it is: a book must stay readable whatever it holds.
    init(stored text: String) {
        self.text = text
    }

    /// The part before the dot, which says what the key names.
    var kind: String {
        String(text.prefix { $0 != "." })
    }

    static let cheeseKind = "cheese"
    static let photoKind = "photo"
    /// The kinds that name pages and photos, so that no attribute kind may take them: a
    /// value keyed `cheese.comte` and the cheese of that key would share one removal.
    static let kindsOfOtherRecords: Set<String> = [cheeseKind, photoKind]

    /// Refuses a key of another kind: a cheese is never keyed `milk.cow`.
    func require(kind expected: String) throws {
        guard kind == expected else {
            throw StarterKeyError.wrongKind(text, expected: expected)
        }
    }

    /// Whether this text can be the part before the dot. An attribute kind's key is that
    /// part of its values' starter keys, so the kinds file is held to the same rule.
    static func isKind(_ text: some StringProtocol) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy { ("a"..."z").contains($0) }
    }

    static func isName(_ text: some StringProtocol) -> Bool {
        !text.isEmpty
            && text.unicodeScalars.allSatisfy {
                ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-"
            }
    }
}

extension StarterKey: Decodable {
    /// A key read from a bundled file is checked like any other new key.
    init(from decoder: any Decoder) throws {
        try self.init(try decoder.singleValueContainer().decode(String.self))
    }
}

enum StarterKeyError: Error, Equatable {
    case malformed(String)
    case wrongKind(String, expected: String)
    /// A starter value cannot be of a kind that names pages or photos.
    case notAValueKind(String)
}
