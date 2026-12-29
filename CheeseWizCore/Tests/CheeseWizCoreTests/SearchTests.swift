import Foundation
import Testing

@testable import CheeseWizCore

struct SearchTests {
    let testBook: TestBook
    let book: Book

    init() throws {
        testBook = try TestBook()
        book = testBook.book
    }

    private func search(_ query: String) throws -> [SearchResult] {
        try SearchIndex(book.snapshot()).results(for: query)
    }

    private func names(_ query: String) throws -> [String] {
        try search(query).map(\.cheese.name)
    }

    @Test func caseAndAccentsAreIgnoredBothWays() throws {
        let comte = book.addCheese(named: "Comté")
        book.addCheese(named: "Brie")
        for query in ["comte", "COMTÉ", " Comté ", "omt", "cómte"] {
            #expect(try search(query).map(\.cheese) == [comte], "\(query)")
        }
        let plain = book.addCheese(named: "Epoisses")
        #expect(try search("époisses").map(\.cheese) == [plain])
    }

    @Test func aQueryWithNoWordInItFindsNothing() throws {
        book.addCheese(named: "Comté")
        for query in ["", "   ", "\n", "\u{200B}"] {
            #expect(try search(query).isEmpty)
        }
        #expect(try search("zamorano").isEmpty)
    }

    /// One cheese for each place search reads, each holding the same word there only.
    @Test func everyPlaceIsReadAndTheRowSaysWhereTheWordWas() throws {
        let named = book.addCheese(named: "Alpine tomme")
        let valued = book.addCheese(named: "Valued")
        let milk = try testBook.addValue(kindKey: "milk", named: "Alpine cow", tickedOn: valued)
        let tagged = book.addCheese(named: "Tagged")
        let tag = try testBook.addValue(kindKey: "tag", named: "alpine", tickedOn: tagged)
        let described = book.addCheese(named: "Described")
        described.changeAbout(to: "Made in Alpine pastures.")
        let recipeNamed = book.addCheese(named: "Recipe named")
        let fondue = try testBook.addRecipe(named: "Alpine fondue", kind: .dish, for: recipeNamed)
        let recipeIngredient = book.addCheese(named: "Recipe ingredient")
        let gratin = try testBook.addRecipe(named: "Gratin", kind: .dish, for: recipeIngredient)
        gratin.changeIngredients(to: "200 g alpine butter")
        let recipeStep = book.addCheese(named: "Recipe step")
        let make = try testBook.addRecipe(named: "Tomme", kind: .make, for: recipeStep)
        make.changeSteps(to: "Warm the milk.\nPress as the Alpine makers do.")
        let tasted = book.addCheese(named: "Tasted")
        let tasting = try testBook.addTasting(to: tasted)
        tasting.notes = "Sweet, alpine, long."
        let made = book.addCheese(named: "Made")
        let entry = try testBook.addJournalEntry(to: try testBook.addBatch(to: made))
        entry.text = "Smells alpine already."
        book.addCheese(named: "Other")

        let results = try search("ALPINE")
        #expect(results.map(\.cheese.name) == [
            "Alpine tomme", "Tagged", "Valued", "Described", "Recipe ingredient", "Recipe named",
            "Recipe step", "Made", "Tasted",
        ])
        #expect(results.map(\.matches) == [
            [.name], [.attribute(tag)], [.attribute(milk)], [.description], [.recipe(gratin)],
            [.recipe(fondue)], [.recipe(make)], [.journalEntry(entry)], [.tasting(tasting)],
        ])
        #expect(results.first?.cheese === named)
    }

    /// Names first, then attributes and tags, the description, recipes, and the logs,
    /// whatever the page order; within one of those, page order.
    @Test func resultsAreOrderedByWhereTheWordWasFoundAndThenByPage() throws {
        let logged = book.addCheese(named: "A logged")
        try testBook.addTasting(to: logged).notes = "nutty"
        let withRecipe = book.addCheese(named: "B with recipe")
        _ = try testBook.addRecipe(named: "Nutty tart", kind: .dish, for: withRecipe)
        let described = book.addCheese(named: "C described")
        described.changeAbout(to: "Nutty and firm.")
        let tagged = book.addCheese(named: "D tagged")
        _ = try testBook.addValue(kindKey: "tag", named: "nutty", tickedOn: tagged)
        book.addCheese(named: "Z nutty")
        book.addCheese(named: "E nutty")
        let second = book.addCheese(named: "Ä described too")
        second.changeAbout(to: "Also nutty.")

        #expect(try names("nutty") == [
            "E nutty", "Z nutty", "D tagged", "Ä described too", "C described", "B with recipe",
            "A logged",
        ])
    }

    @Test func aWordFoundInTheNameIsReportedThereAlthoughOtherPlacesHoldItToo() throws {
        let cheese = book.addCheese(named: "Goat tomme")
        cheese.changeAbout(to: "A goat cheese.")
        _ = try testBook.addValue(kindKey: "milk", named: "Goat", tickedOn: cheese)
        #expect(try search("goat").map(\.matches) == [[.name]])
    }

    @Test func everyWordHasToBeFoundAndTheRowRanksByTheLastPlaceItNeeded() throws {
        let both = book.addCheese(named: "Blue goat")
        let needsMilk = book.addCheese(named: "Aged blue")
        let goat = try testBook.addValue(kindKey: "milk", named: "Goat", tickedOn: needsMilk)
        let needsNotes = book.addCheese(named: "A blue")
        let tasting = try testBook.addTasting(to: needsNotes)
        tasting.notes = "From a goat farm."
        book.addCheese(named: "Blue cow")
        book.addCheese(named: "Goat log")

        let results = try search("goat  BLUE")
        #expect(results.map(\.cheese) == [both, needsMilk, needsNotes])
        #expect(results.map(\.matches) == [
            [.name], [.name, .attribute(goat)], [.name, .tasting(tasting)],
        ])
    }

    @Test func aWordIsNotPiecedTogetherFromTwoPlaces() throws {
        let cheese = book.addCheese(named: "Brie")
        cheese.changeAbout(to: "noir")
        let recipe = try testBook.addRecipe(named: "Tart", kind: .dish, for: cheese)
        recipe.changeIngredients(to: "flour")
        #expect(try search("brienoir").isEmpty)
        #expect(try search("brie noir").count == 1)
        // A recipe's name and text are one place, and still a word does not span them.
        #expect(try search("tartflour").isEmpty)
        #expect(try search("tart flour").map(\.matches) == [[.recipe(recipe)]])
    }

    @Test func theNewestLogThatHoldsTheWordIsTheOneReported() throws {
        let cheese = book.addCheese()
        let older = try book.addTasting(to: cheese, on: moment(1_000))
        let newer = try book.addTasting(to: cheese, on: moment(2_000))
        let newest = try book.addTasting(to: cheese, on: moment(3_000))
        older.notes = "grassy"
        newer.notes = "Grassy again"
        newest.notes = "sharp"
        #expect(try search("grassy").map(\.matches) == [[.tasting(newer)]])
    }

    /// The design lists tasting notes and journal entries; where a cheese was bought and
    /// a batch's own fields are not among them.
    @Test func whereACheeseWasBoughtAndABatchsOwnNotesAreNotRead() throws {
        let cheese = book.addCheese()
        try testBook.addTasting(to: cheese).whereBought = "Marketstall"
        let batch = try testBook.addBatch(to: cheese)
        batch.milkSource = "Farmgate"
        batch.verdictNotes = "Verdictword"
        for query in ["marketstall", "farmgate", "verdictword"] {
            #expect(try search(query).isEmpty, "\(query)")
        }
    }

    // MARK: Only what is in the book

    @Test func aPageThatIsOutOfTheBookIsNotFound() throws {
        let standing = book.addCheese(named: "Tomme one")
        let deleted = book.addCheese(named: "Tomme two")
        try book.delete(deleted)
        let setAside = book.addCheese(named: "Tomme three")
        testBook.insert(Removal(target: setAside.removalTarget, action: .unknown("archive")))
        let key = try StarterKey("cheese.tomme")
        let keeper = testBook.insert(
            try Cheese(starterKey: key, name: "Tomme four", createdDate: moment(1))
        )
        let copy = testBook.insert(
            try Cheese(starterKey: key, name: "Tomme four", createdDate: moment(2))
        )
        copy.mergedIntoIdentifier = keeper.recordIdentifier
        testBook.insert(Cheese(name: "Tomme five", recordIdentifier: UnsetValue.identifier))

        #expect(try search("tomme").map(\.cheese) == [keeper, standing])
    }

    @Test func aValueCountsForAPageOnlyWhileThePageShowsIt() throws {
        let cheese = book.addCheese(named: "Comté")
        let cow = try testBook.addValue(kindKey: "milk", named: "Cow", tickedOn: cheese)
        let tag = try testBook.addValue(kindKey: "tag", named: "holiday", tickedOn: cheese)
        #expect(try search("cow").map(\.matches) == [[.attribute(cow)]])

        try book.untick(cow, on: cheese)
        #expect(try search("cow").isEmpty)
        try book.delete(tag)
        #expect(try search("holiday").isEmpty)
    }

    /// The page shows the keeper for a tick on a copy, so the keeper's name is what is
    /// read. The copy's own name is hidden with the copy.
    @Test func aTickOnAFoldedCopyCountsUnderItsKeepersName() throws {
        let cheese = book.addCheese(named: "Comté")
        let keeper = testBook.insert(AttributeValue(kindKey: "milk", name: "Cow"))
        let copy = testBook.insert(AttributeValue(kindKey: "milk", name: "Vache"))
        copy.mergedIntoIdentifier = keeper.recordIdentifier
        cheese.attributeValues = [copy]

        #expect(try search("cow").map(\.matches) == [[.attribute(keeper)]])
        #expect(try search("vache").isEmpty)
    }

    @Test func aStarterTickThatWasRemovedIsNotRead() throws {
        let comte = testBook.insert(try Cheese(starterKey: try StarterKey("cheese.comte"), name: "Comté"))
        let cow = testBook.insert(try AttributeValue(starterKey: try StarterKey("milk.cow"), name: "Cow"))
        comte.attributeValues = [cow]
        testBook.insert(
            Removal(
                target: .starterTick(cheese: try StarterKey("cheese.comte"), value: try StarterKey("milk.cow")),
                action: .remove
            )
        )
        #expect(try search("cow").isEmpty)
        #expect(try search("comte").count == 1)
    }

    @Test func aRecipeCountsOnlyWhileItIsInTheBookAndOnTheCheese() throws {
        let cheese = book.addCheese(named: "Comté")
        let fondue = try testBook.addRecipe(named: "Fondue", kind: .dish, for: cheese)
        // A recipe with no cheese is in Contents and nowhere else: it makes no row.
        try book.addRecipe(named: "Fondue for none", kind: .dish)
        #expect(try search("fondue").map(\.matches) == [[.recipe(fondue)]])

        try book.delete(fondue)
        #expect(try search("fondue").isEmpty)
        try book.restore(fondue)
        try book.unlink(fondue, from: cheese)
        #expect(try search("fondue").isEmpty)
    }

    @Test func aLogThatHasNotArrivedIsNotRead() throws {
        let cheese = book.addCheese()
        let tasting = testBook.insert(Tasting(date: .now, recordIdentifier: UnsetValue.identifier))
        tasting.notes = "halfway"
        tasting.cheese = cheese
        #expect(try search("halfway").isEmpty)
    }

    @Test func everyValueOfAPageIsReadNotOnlyItsFirst() throws {
        let cheese = book.addCheese(named: "Comté")
        let values = try ["Alpine", "Cow", "Firm", "Jura"].map { name in
            try testBook.addValue(kindKey: "tag", named: name, tickedOn: cheese)
        }
        for value in values {
            #expect(try search(value.name).map(\.matches) == [[.attribute(value)]])
        }
    }
}
