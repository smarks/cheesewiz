/// Records in name order, to be narrowed by what the reader types. Each name is read and
/// folded once, when the list is made, so that a thousand of them can be narrowed on every
/// keystroke.
public struct NameList<Record> {
    private let entries: [(record: Record, foldedName: String)]

    init(_ entries: [(record: Record, foldedName: String)]) {
        self.entries = entries
    }

    public var isEmpty: Bool { entries.isEmpty }

    /// Those whose names hold the text, read as a name is. Text that shows nothing narrows
    /// nothing.
    public func holding(_ typed: String) -> [Record] {
        let text = TypedName(showing: typed)?.folded
        return entries.filter { text.map($0.foldedName.contains) ?? true }.map(\.record)
    }
}

extension BookSnapshot {
    /// Every page, for a list to pick cheeses from.
    public var cheesesByName: NameList<Cheese> {
        NameList(NameOrder.sortedWithFoldedNames(cheeses, by: \.name))
    }

    /// The recipes in the book that a cheese does not have.
    public func recipes(notOf cheese: Cheese) -> NameList<Recipe> {
        let linked = Set(recipes(of: cheese).map(ObjectIdentifier.init))
        let others = recipes.filter { !linked.contains(ObjectIdentifier($0)) }
        return NameList(NameOrder.sortedWithFoldedNames(others, by: \.name))
    }
}
