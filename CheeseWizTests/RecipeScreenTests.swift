import CheeseWizCore
import Foundation
import Observation
import Testing

@testable import CheeseWiz

/// What the screens of the recipes do to the open book.
@MainActor
struct RecipeScreenTests {
    private let test: TestOpenBook
    private let comte: Cheese
    private let gruyere: Cheese
    private var book: OpenBook { test.book }

    init() throws {
        test = try TestOpenBook(cheeses: "Comté", "Gruyère")
        comte = try #require(test.book.snapshot.cheeses.first)
        gruyere = try #require(test.book.snapshot.cheeses.last)
    }

    private func addedRecipe(_ kind: RecipeKind = .dish) throws -> Recipe {
        let comte = comte
        return try #require(
            book.change { try $0.addRecipe(named: "Fondue", kind: kind, for: comte) }
        )
    }

    @Test(arguments: RecipeKind.allCases)
    func aNewRecipeIsOnTheCheeseAndOpenOverItsList(kind: RecipeKind) throws {
        book.open(.recipes(comte))
        book.addRecipe(kind, to: comte)
        let recipe = try #require(book.snapshot.recipes(of: comte).first)
        #expect(recipe.kind == kind)
        #expect(book.screens == [.recipes(comte), .recipe(recipe)])
    }

    @Test func aTickLinksARecipeAndUntickingTakesItOffThatCheeseOnly() throws {
        let fondue = try addedRecipe()
        book.toggle(fondue, on: gruyere)
        #expect(book.snapshot.cheeses(of: fondue) == [comte, gruyere])

        book.toggle(fondue, on: comte)
        #expect(book.snapshot.recipes(of: comte).isEmpty)
        #expect(book.snapshot.recipes(of: gruyere) == [fondue])
        #expect(book.snapshot.recipes == [fondue])
        let reopened = try test.reopened().snapshot
        #expect(reopened.cheeses.map { reopened.recipes(of: $0).count } == [0, 1])
    }

    /// A screen that is still open when its recipe goes would be drawn once without it.
    @Test func aDeletedRecipesScreensAreGoneBeforeItIs() throws {
        let fondue = try addedRecipe()
        book.toggle(fondue, on: gruyere)
        for screen in [Screen.recipes(comte), .recipe(fondue), .photosOfRecipe(fondue)] {
            book.open(screen)
        }
        let book = book
        nonisolated(unsafe) var openWhenItWent: [Screen]?
        withObservationTracking {
            _ = book.snapshot
        } onChange: {
            MainActor.assumeIsolated { openWhenItWent = book.screens }
        }
        book.delete(fondue)
        #expect(openWhenItWent == [.recipes(comte)])
        #expect(book.screens == [.recipes(comte)])
        #expect(book.snapshot.deletedRecipes == [fondue])
        for cheese in [comte, gruyere] { #expect(book.snapshot.recipes(of: cheese).isEmpty) }
        #expect(book.troubles.isEmpty)
    }

    /// The message still shows while the answer is carried out, and is not to change then.
    @Test func theQuestionSaysHowManyCheesesARecipeIsOnAsItWasAsked() throws {
        let fondue = try addedRecipe()
        #expect(
            String(localized: TakingOff(fondue, in: book.snapshot).message)
                .hasPrefix("It is on this cheese only.")
        )
        book.toggle(fondue, on: gruyere)
        let question = TakingOff(fondue, in: book.snapshot)
        book.toggle(fondue, on: comte)
        #expect(String(localized: question.message).hasPrefix("It is on 2 cheeses."))
        #expect(
            String(localized: question.title) == "Take “Fondue” off this cheese, or delete it?"
        )
    }

    @Test func aRecipeWithNoNameHasWordsToStandInForIt() throws {
        let recipe = try addedRecipe()
        #expect(recipe.displayName == "Fondue")
        recipe.rename(to: " ")
        #expect(recipe.displayName == "Unnamed recipe")
    }
}
