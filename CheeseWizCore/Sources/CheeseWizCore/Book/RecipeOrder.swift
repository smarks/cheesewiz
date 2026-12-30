/// The orders the recipes of a cheese can be put in. Among equals they go by name, or by
/// record identifier, so that two of one name keep their places each time the list is read.
public enum RecipeOrder: CaseIterable, Sendable {
    /// A to Z.
    case name
    /// By the date they were added to the book, the latest first.
    case dateAdded
    /// The dishes, then the makes, each A to Z.
    case kind

    public func sorted(_ recipes: [Recipe]) -> [Recipe] {
        switch self {
        case .name: return NameOrder.sorted(recipes, by: \.name)
        case .dateAdded: return LogOrder.newestFirst(recipes, dated: \.createdDate)
        case .kind:
            let byKind = Dictionary(grouping: NameOrder.sorted(recipes, by: \.name), by: \.kind)
            // Last, those of a kind that a later version of the app wrote.
            let kinds = RecipeKind.allCases.map(Optional.some) + [nil]
            return kinds.flatMap { byKind[$0] ?? [] }
        }
    }
}

/// Which of a cheese's recipes are shown.
public enum RecipeFilter: CaseIterable, Sendable {
    case all
    case dishes
    case makes

    public func shows(_ recipe: Recipe) -> Bool {
        switch self {
        case .all: true
        case .dishes: recipe.kind == .dish
        case .makes: recipe.kind == .make
        }
    }
}
