import CheeseWizCore

/// The names of a cheese's values, by kind, in the order the page shows them.
struct CheeseValues {
    struct OfKind: Identifiable {
        let kind: AttributeKind
        let names: [String]
        var id: String { kind.key }
    }

    let rows: [OfKind]
    /// The places the map will pin.
    let regions: [String]

    @MainActor
    init(of cheese: Cheese, in book: OpenBook) {
        let ticked = Dictionary(
            grouping: book.snapshot.values(tickedOn: cheese),
            by: \.kindKey
        )
        rows = book.kinds.all.map { kind in
            OfKind(kind: kind, names: (ticked[kind.key] ?? []).map(\.name))
        }
        regions = rows.filter(\.kind.geocodes).flatMap(\.names)
    }
}
