import Foundation

/// The standing values and tags in name order, each with its kind and its folded name,
/// worked out once. Every list of values a screen shows, and search, reads from here, so
/// that no name is folded and no stored value read once for each page it is ticked on.
struct ValueCatalog {
    struct Entry {
        let value: AttributeValue
        let kindKey: String
        let foldedName: String
        /// The value's place among all the standing values, in name order.
        let rank: Int
    }

    private let entries: [ObjectIdentifier: Entry]
    private let ofKinds: [String: [AttributeValue]]

    init(standing: [AttributeValue]) {
        var entries: [ObjectIdentifier: Entry] = [:]
        var ofKinds: [String: [AttributeValue]] = [:]
        let ordered = NameOrder.sortedWithFoldedNames(standing, by: \.name)
        for (rank, named) in ordered.enumerated() {
            let kindKey = named.record.kindKey
            entries[ObjectIdentifier(named.record)] = Entry(
                value: named.record,
                kindKey: kindKey,
                foldedName: named.foldedName,
                rank: rank
            )
            ofKinds[kindKey, default: []].append(named.record)
        }
        self.entries = entries
        self.ofKinds = ofKinds
    }

    /// The standing values of one kind, in name order.
    func values(ofKindKey kindKey: String) -> [AttributeValue] {
        ofKinds[kindKey] ?? []
    }

    /// The entries of these values, in name order. A value that is not standing has none.
    func entries(of values: [AttributeValue]) -> [Entry] {
        values.compactMap { entries[ObjectIdentifier($0)] }.sorted { $0.rank < $1.rank }
    }
}
