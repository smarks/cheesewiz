#if DEBUG
    import CheeseWizCore

    /// A recipe with long texts and a long name, on every cheese of `FixtureBook.recipes` and
    /// followed by two batches.
    enum FixtureRecipes {
        static func add(to book: Book) throws {
            let cheeses = try book.snapshot().cheeses
            let recipe = try book.addRecipe(
                named: "Washed-rind tomme aged on spruce boards",  // not displayed
                kind: .make
            )
            recipe.changeIngredients(
                to: """
                    20 liters raw cow’s milk, evening and morning
                    1/4 teaspoon mesophilic culture
                    4 ml calf rennet in 60 ml cool water
                    Coarse salt, about 2% of the weight of the cheese
                    """  // not displayed
            )
            recipe.changeSteps(
                to: """
                    Warm the milk to 32 °C and stir in the culture. Leave it for 45 minutes.
                    Add the rennet. Cut when it breaks clean, to the size of hazelnuts.
                    Stir, and warm slowly to 38 °C over 30 minutes.
                    Drain, fill the mold and press overnight, turning twice.
                    Salt, then wash the rind with brine every other day for six weeks.
                    """  // not displayed
            )
            for cheese in cheeses { try book.link(recipe, to: cheese) }
            for cheese in cheeses.prefix(2) {
                try book.setRecipe(recipe, followedBy: book.addBatch(to: cheese))
            }
        }
    }
#endif
