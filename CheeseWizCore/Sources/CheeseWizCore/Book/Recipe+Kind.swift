extension Recipe {
    /// Why the recipe cannot be given this kind, or nil when it can. A make recipe that
    /// batches follow cannot become a dish: each of those batches would be left following a
    /// recipe that makes no cheese.
    func problem(withChangingKindTo newKind: RecipeKind) -> BookError? {
        // Nothing to change, and so nothing to refuse: a dish that a batch from another
        // device follows is not turned away for staying a dish.
        guard newKind == .dish, kind != .dish else { return nil }
        let followers = (batches ?? []).filter(\.isPresent).count
        return followers == 0 ? nil : .batchesFollowRecipe(followers)
    }
}

extension BookSnapshot {
    /// Why a recipe cannot be given this kind, or nil when it can. `Book.changeKind` throws
    /// the same error, so a screen can disable the choice, and say why, before it is pressed.
    public func problem(
        withChangingKindOf recipe: Recipe,
        to kind: RecipeKind
    ) -> BookError? {
        recipe.problem(withChangingKindTo: kind)
    }
}
