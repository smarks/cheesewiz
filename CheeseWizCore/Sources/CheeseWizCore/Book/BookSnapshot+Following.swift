/// The recipes that batches follow.
extension BookSnapshot {
    /// The recipes a batch can be said to have followed, A to Z: every make recipe in the
    /// book, whichever cheeses it is linked to, and those linked to none.
    public var makeRecipes: [Recipe] {
        recipes.filter { $0.kind == .make }
    }

    /// The recipe a batch followed, while that recipe is in Deleted. The batch follows it
    /// again once it is restored, so its screen says where the recipe is, and not that
    /// there was none.
    public func deletedRecipe(followedBy batch: Batch) -> Recipe? {
        batch.recipe.flatMap { recipe in deletedRecipes.first { $0 === recipe } }
    }
}
