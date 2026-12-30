import CheeseWizCore

/// A cheese's values, by kind, in the order the page shows them.
struct CheeseValues {
    struct OfKind: Identifiable {
        let kind: AttributeKind
        let values: [AttributeValue]
        var names: [String] { values.map(\.name) }
        var id: String { kind.key }
    }

    let rows: [OfKind]

    @MainActor
    init(of cheese: Cheese, in book: OpenBook) {
        let ticked = Dictionary(
            grouping: book.snapshot.values(tickedOn: cheese),
            by: \.kindKey
        )
        rows = book.kinds.all.map { OfKind(kind: $0, values: ticked[$0.key] ?? []) }
    }
}
