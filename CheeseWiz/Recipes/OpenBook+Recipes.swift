import CheeseWizCore

extension OpenBook {
    /// Adds a recipe to a cheese and opens it, to be named.
    func addRecipe(_ kind: RecipeKind, to cheese: Cheese) {
        if let recipe = change({ try $0.addRecipe(kind: kind, for: cheese) }) {
            open(.recipe(recipe))
        }
    }

    /// Puts a recipe on a cheese, or takes it off the cheese that has it.
    func toggle(_ recipe: Recipe, on cheese: Cheese) {
        let isLinked = snapshot.recipes(of: cheese).contains(recipe)
        change { book in
            if isLinked {
                try book.unlink(recipe, from: cheese)
            } else {
                try book.link(recipe, to: cheese)
            }
        }
    }

    /// Moves a recipe to Deleted. The screens that show it go first.
    func delete(_ recipe: Recipe) {
        screens.removeAll { $0 == .recipe(recipe) || $0 == .photosOfRecipe(recipe) }
        change { try $0.delete(recipe) }
    }
}
