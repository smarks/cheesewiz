import Foundation

/// The standing values and tags of the kinds this version knows, in name order, each with
/// its kind and its folded name, worked out once. Every list of values a screen shows,
/// and search, reads from here, so that no name is folded and no stored value read once
/// for each page it is ticked on.
struct ValueCatalog {
    struct Entry {
        let value: AttributeValue
        let kindKey: String
        let foldedName: String
        /// The value's place among all the standing values, in name order.
        let rank: Int
        /// Its place in the order that picks a keeper among duplicates.
        let keeperOrder: Int
    }

    private let entries: [ObjectIdentifier: Entry]
    private let ofKinds: [String: [Entry]]

    /// The standing values of each kind have to come in the order that picks a keeper,
    /// as a `ValueReading` gives them. A value of a kind that is not among `kindKeys` is
    /// left out: a later version of the app may have written a kind this one has no
    /// place to show, and no name for.
    init(standing: [AttributeValue], ofKinds kindKeys: Set<String>) {
        let keeperOrders = Dictionary(
            uniqueKeysWithValues: standing.enumerated().map { (ObjectIdentifier($1), $0) }
        )
        var entries: [ObjectIdentifier: Entry] = [:]
        var ofKinds: [String: [Entry]] = [:]
        let ordered = NameOrder.sortedWithFoldedNames(standing, by: \.name)
        for (rank, named) in ordered.enumerated() {
            let kindKey = named.record.kindKey
            guard kindKeys.contains(kindKey) else { continue }
            let entry = Entry(
                value: named.record,
                kindKey: kindKey,
                foldedName: named.foldedName,
                rank: rank,
                keeperOrder: keeperOrders[ObjectIdentifier(named.record)] ?? rank
            )
            entries[ObjectIdentifier(named.record)] = entry
            ofKinds[entry.kindKey, default: []].append(entry)
        }
        self.entries = entries
        self.ofKinds = ofKinds
    }

    /// The standing values of one kind, in name order.
    func values(ofKindKey kindKey: String) -> [AttributeValue] {
        (ofKinds[kindKey] ?? []).map(\.value)
    }

    /// The standing value of a kind that has this folded name. Two can have it until the
    /// next pass folds them; the one given is then the keeper-to-be. This is the one
    /// place that says which value a typed name means.
    func value(ofKindKey kindKey: String, foldedName: String) -> AttributeValue? {
        (ofKinds[kindKey] ?? []).filter { $0.foldedName == foldedName }
            .min { $0.keeperOrder < $1.keeperOrder }?
            .value
    }

    /// The standing values of a kind whose names hold this folded text, in name order;
    /// all of them when the text is empty.
    func values(ofKindKey kindKey: String, holding foldedText: String) -> [AttributeValue] {
        (ofKinds[kindKey] ?? [])
            .filter { foldedText.isEmpty || $0.foldedName.contains(foldedText) }
            .map(\.value)
    }

    /// The entries of these values, in name order. A value that is not standing has none.
    func entries(of values: [AttributeValue]) -> [Entry] {
        values.compactMap { entries[ObjectIdentifier($0)] }.sorted { $0.rank < $1.rank }
    }
}
