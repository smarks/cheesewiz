import XCTest

/// The recipes of a cheese, and a recipe.
final class RecipeTests: BookTestCase {
    /// The app is ended without warning in the middle, and what was done holds.
    @MainActor
    func testARecipeIsWrittenLinkedTakenOffAndDeleted() {
        launch(.newOnDisk)
        expect(nameField, toRead: "Brie de Meaux")
        openRecipes(counted: 0)
        expect(element("page-title"), toRead: "Recipes · Brie de Meaux")
        expect(element("no-recipes"), toRead: "No recipes yet")

        choose("New make recipe", in: element("add-recipe"))
        type("Washed tomme\n", into: element("recipe-name"))
        fill("recipe-ingredients", with: "Raw milk, 20 liters.")
        fill("recipe-steps", with: "Press it overnight.")
        keepScreenshot(named: "Recipe")

        scrollIntoReach(button("choose-cheeses"))
        press(button("choose-cheeses"))
        type("comte", into: pressed(element("picker-search")))
        press(row("Comté"))
        wait(until: "Comté is ticked") { row("Comté").isSelected }
        keepScreenshot(named: "Cheeses of a recipe")
        press(button("picker-done"))
        press(app.buttons.matching(identifier: "recipe-cheese")["Comté"].firstMatch)

        // Pressing the chip turned to the page of the second cheese.
        expect(nameField, toRead: "Comté")
        openRecipes(counted: 4)
        press(tile("Washed tomme"))
        expect(element("recipe-name"), toRead: "Washed tomme")
        goBack()
        expect(element("page-title"), toRead: "Recipes · Comté")

        app.terminate()
        launch(.keptOnDisk)
        expect(nameField, toRead: "Comté")
        press(button("previous-page"))
        openRecipes(counted: 1)
        press(button("select-recipes"))
        XCTAssertFalse(button("remove-recipe").isEnabled)
        expect(
            element("recipes-state"),
            toRead: "Choose a recipe to take off this cheese or to delete."
        )
        press(tile("Washed tomme"))
        expect(element("recipes-state"), toRead: "“Washed tomme” is chosen.")
        press(button("remove-recipe"))
        keepScreenshot(named: "Take off or delete")
        press(app.buttons["Take it off this cheese"].firstMatch)
        expect(element("no-recipes"), toRead: "No recipes yet")
        goBack()
        press(button("next-page"))
        openRecipes(counted: 4)
        press(tile("Washed tomme"))
        expect(element("recipe-ingredients"), toRead: "Raw milk, 20 liters.")
        expect(element("recipe-steps"), toRead: "Press it overnight.")
        scrollIntoReach(button("delete-recipe"))
        press(button("delete-recipe"))
        press(app.buttons["Move to Deleted"].firstMatch)
        expect(element("page-title"), toRead: "Recipes · Comté")
        wait(until: "the recipe is gone") { !tile("Washed tomme").exists }

        app.terminate()
        launch(.keptOnDisk)
        expect(nameField, toRead: "Comté")
        expect(button("recipe-count"), toRead: "Recipes · 3")
        press(button("previous-page"))
        expect(button("recipe-count"), toRead: "Recipes · 0")
    }

    @MainActor
    func testRecipesAreFilteredSortedAndLinkedAndAMakeThatIsFollowedStaysOne() {
        launch(.recipes)
        press(button("next-page"))
        openRecipes(counted: 4)
        let tomme = "Washed-rind tomme aged on spruce boards"
        expectTiles(["Alpine tomme", "Fondue", "Gougères", tomme])
        keepScreenshot(named: "Recipes")
        choose("Kind", in: element("recipe-order"))
        expectTiles(["Fondue", "Gougères", "Alpine tomme", tomme])
        press(app.buttons["Dishes"].firstMatch)
        expectTiles(["Fondue", "Gougères"])

        choose("Link an existing recipe…", in: element("add-recipe"))
        press(row("Caprese, dish"))
        keepScreenshot(named: "Linking a recipe")
        press(button("picker-done"))
        expectTiles(["Caprese", "Fondue", "Gougères"])

        press(app.buttons["Makes"].firstMatch)
        press(tile(tomme))
        expect(
            element("recipe-kind-reason"),
            toRead: "2 makes follow this recipe, so it cannot become a dish."
        )
        XCTAssertFalse(app.buttons["Dish"].firstMatch.isEnabled)
        goBack()
        press(tile("Alpine tomme"))
        press(app.buttons["Dish"].firstMatch)
        wait(until: "it is a dish") { app.buttons["Dish"].firstMatch.isSelected }
        XCTAssertFalse(element("recipe-kind-reason").exists)
    }

    #if os(iOS)
        /// Kept to be looked at; the test itself asks only that all of it can be reached.
        @MainActor
        func testARecipeIsReadAndChosenInTheLargestText() {
            launch(.recipes, inLargestText: true)
            openRecipes(counted: 1)
            keepScreenshot(named: "Largest text, recipes")
            press(button("select-recipes"))
            keepScreenshot(named: "Largest text, choosing")
            press(button("select-recipes"))
            // Near its top: the bar covers the rest.
            element("recipe-tile")
                .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05))
                .tap()
            wait(until: "the recipe is open") { element("recipe-name").exists }
            keepScreenshot(named: "Largest text, recipe")
            scrollIntoReach(button("choose-cheeses"))
            keepScreenshot(named: "Largest text, cheeses")
            press(button("choose-cheeses"))
            wait(until: "the picker is open") { element("picker-row").exists }
            keepScreenshot(named: "Largest text, picker")
            press(button("picker-done"))
            scrollIntoReach(button("delete-recipe"))
            keepScreenshot(named: "Largest text, delete")
        }
    #endif
}

extension BookTestCase {
    /// Opens the recipes from the foot of a cheese's page, which says how many there are.
    @MainActor
    fileprivate func openRecipes(counted count: Int) {
        let link = button("recipe-count")
        expect(link, toRead: "Recipes · \(count)")
        scrollIntoReach(link)
        press(link)
    }

    @MainActor
    fileprivate func tile(_ name: String) -> XCUIElement {
        app.buttons.matching(identifier: "recipe-tile")[name].firstMatch
    }

    /// A row of the picker, by its words.
    @MainActor
    fileprivate func row(_ words: String) -> XCUIElement {
        app.buttons.matching(identifier: "picker-row")[words].firstMatch
    }

    @MainActor
    fileprivate func expectTiles(_ names: [String]) {
        let tiles = app.buttons.matching(identifier: "recipe-tile")
        wait(until: "the tiles are \(names)") {
            tiles.allElementsBoundByIndex.map(\.label) == names
        }
    }

    @MainActor
    fileprivate func pressed(_ element: XCUIElement) -> XCUIElement {
        press(element)
        return element
    }

    @MainActor
    fileprivate func fill(_ identifier: String, with text: String) {
        scrollIntoReach(element(identifier))
        edit(element(identifier))
        type(text, into: element(identifier))
        endTyping()
    }
}
