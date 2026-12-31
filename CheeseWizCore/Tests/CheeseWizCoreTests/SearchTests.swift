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

    /// By the name alone, whatever a recipe has in it and whether a cheese has it or not.
    @Test func recipesAreFoundByTheWordsOfTheirNamesInNameOrder() throws {
        let gratin = try book.addRecipe(named: "Gratin d’Époisses", kind: .dish)
        let fondue = try book.addRecipe(named: "Fondue, Époisses", kind: .dish)
        fondue.changeSteps(to: "Grate")
        let brie = book.addCheese(named: "Brie")
        try book.link(fondue, to: brie)
        let index = try SearchIndex(book.snapshot())
        #expect(index.recipes(named: "epoisses") == [fondue, gratin])
        #expect(index.recipes(named: "ÉPOISSES gratin") == [gratin])
        for query in ["grate", "brie", "fondue gratin", "", " ,"] {
            #expect(index.recipes(named: query) == [], "\(query)")
        }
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
        let older = try book.addTasting(to: cheese, on: day("2026-10-01"))
        let newer = try book.addTasting(to: cheese, on: day("2026-10-02"))
        let newest = try book.addTasting(to: cheese, on: day("2026-10-03"))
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
        let tasting = testBook.insert(Tasting(day: .today,recordIdentifier: UnsetValue.identifier))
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

    // MARK: Punctuation

    @Test(arguments: [
        ("Brie de Meaux", ["brie,", "brie.", "\"brie\"", "(brie)", "brie, meaux", "brie;meaux", "brie/meaux", "meaux_brie"]),
        ("Saint Nectaire", ["saint-nectaire", "saint\u{2013}nectaire", "nectaire-saint"]),
        ("Saint-Nectaire", ["saint nectaire", "nectaire", "saint-nectaire", "-nectaire-"]),
        ("Fourme d\u{2019}Ambert", ["dambert", "d'ambert", "d\u{2019}ambert", "d ambert", "ambert", "fourme dambert"]),
        ("Vacherin Mont d'Or", ["mont dor", "mont d'or", "d'or", "dor", "mont-d'or"]),
        ("Rock & Roll", ["rock roll", "rock & roll", "rock&roll"]),
        ("Salt + Pepper Jack", ["salt+pepper", "salt + pepper", "pepper+jack", "salt=pepper|jack"]),
        ("Half&Half", ["half+half", "half~half", "^half"]),
        ("Cheddar<3", ["cheddar 3", "cheddar<3", "cheddar>3"]),
        ("50% Fat", ["50%", "$50", "\u{20AC}50", "50\u{00D7}fat"]),
    ])
    func punctuationSeparatesWordsAndAnApostropheIsDropped(name: String, queries: [String]) throws {
        let cheese = book.addCheese(named: name)
        book.addCheese(named: "Tomme")
        let index = try SearchIndex(book.snapshot())
        for query in queries {
            #expect(index.results(for: query).map(\.cheese) == [cheese], "\(query)")
        }
    }

    @Test func wordsThatPunctuationSeparatesAreNotReadAsOne() throws {
        book.addCheese(named: "Saint-Nectaire")
        book.addCheese(named: "Brie, de Meaux")
        #expect(try search("saintnectaire").isEmpty)
        #expect(try search("briede").isEmpty)
    }

    @Test(arguments: [
        "&", ",", "'", "-", "...", " - ", "\u{2019}", "(", "\u{00BF}?", "+", "=", "$", "^", "~|", "<>",
    ])
    func aQueryOfPunctuationOrSymbolsAloneFindsNothing(query: String) throws {
        book.addCheese(named: "Rock & Roll, d'Or - (aged) + $5 = <3 ^ ~ |")
        #expect(try search(query).isEmpty)
    }

    /// A picture is something a reader may look for, so it is not read as a break: not
    /// an emoji, not the skin tone that follows one, not an arrow that is an emoji, and
    /// not a sign such as the one for degrees.
    @Test func anEmojiIsLeftWholeAndSeparatesNoWords() throws {
        let cheese = book.addCheese(named: "Fromage\u{1F9C0}fort \u{1F44D}\u{1F3FD}")
        book.addCheese(named: "Tomme")
        #expect(try search("\u{1F9C0}").map(\.cheese) == [cheese])
        #expect(try search("\u{1F44D}\u{1F3FD}").map(\.cheese) == [cheese])
        #expect(FoldedText(folding: "fromage\u{1F9C0}fort").words.count == 1)
        #expect(FoldedText(folding: "a\u{1F44D}\u{1F3FD}b").words.count == 1)
        #expect(FoldedText(folding: "left\u{2194}right").words.count == 1)
        #expect(FoldedText(folding: "45\u{00B0}").words.count == 1)
        #expect(FoldedText(folding: "45\u{00B0}c").words.count == 1)
    }

    @Test func punctuationIsReadTheSameWayInEveryPlace() throws {
        let cheese = book.addCheese(named: "Tomme")
        cheese.changeAbout(to: "Nutty;sweet. The maker's own.")
        let tag = try testBook.addValue(kindKey: "tag", named: "holiday-board", tickedOn: cheese)
        let milk = try testBook.addValue(kindKey: "milk", named: "Cow's", tickedOn: cheese)

        #expect(try search("nutty sweet").map(\.matches) == [[.description]])
        #expect(try search("makers").map(\.matches) == [[.description]])
        #expect(try search("holiday board").map(\.matches) == [[.attribute(tag)]])
        #expect(try search("cows").map(\.matches) == [[.attribute(milk)]])
    }

    // MARK: Ranking

    @Test func aCheeseNamedByOneWordComesBeforeOneThatOnlyMentionsThemAll() throws {
        let comte = book.addCheese(named: "Comté")
        let fondue = try testBook.addRecipe(named: "Fondue", kind: .dish, for: comte)
        let abondance = book.addCheese(named: "Abondance")
        abondance.changeAbout(to: "Good in a fondue. A cousin of comte.")

        let results = try search("comte fondue")
        #expect(results.map(\.cheese) == [comte, abondance])
        #expect(results.map(\.matches) == [[.name, .recipe(fondue)], [.description]])
    }

    /// Ranked by the best place first, and only then by the worst place needed. Page
    /// order alone would give Azul, Blue, Blue log, Cow Blue, Tagged.
    @Test func rowsAreRankedByTheBestPlaceThenTheWorstPlaceNeeded() throws {
        let azul = book.addCheese(named: "Azul")
        azul.changeAbout(to: "blue cow milk")
        let blue = book.addCheese(named: "Blue")
        _ = try testBook.addValue(kindKey: "milk", named: "Cow", tickedOn: blue)
        let log = book.addCheese(named: "Blue log")
        try testBook.addTasting(to: log).notes = "from a cow"
        let both = book.addCheese(named: "Cow Blue")
        let tagged = book.addCheese(named: "Tagged")
        _ = try testBook.addValue(kindKey: "tag", named: "blue", tickedOn: tagged)
        tagged.changeAbout(to: "cow")

        #expect(try search("blue cow").map(\.cheese) == [both, blue, log, tagged, azul])
    }

    /// Page order alone would give Aubrieville, Azure Brie, Brie, Brie de Meaux, Camembert.
    @Test func amongNamesTheWholeNameComesFirstThenABeginningThenAWordsBeginning() throws {
        let inside = book.addCheese(named: "Aubrieville")
        let word = book.addCheese(named: "Azure Brie")
        let whole = book.addCheese(named: "Brie")
        let beginning = book.addCheese(named: "Brie de Meaux")
        let described = book.addCheese(named: "Camembert")
        described.changeAbout(to: "Like brie, smaller.")
        #expect(try book.snapshot().cheeses == [inside, word, whole, beginning, described])

        #expect(try search("brie").map(\.cheese) == [whole, beginning, word, inside, described])
        #expect(try search("BRIE!").map(\.cheese) == [whole, beginning, word, inside, described])
    }

    /// Page order alone would put the name in quotation marks first.
    @Test func punctuationAroundANameDoesNotChangeHowItFits() throws {
        let beginning = book.addCheese(named: "\"Brie\" de Meaux")
        let whole = book.addCheese(named: "(Brie).")
        #expect(try book.snapshot().cheeses == [beginning, whole])
        #expect(try search("brie").map(\.cheese) == [whole, beginning])
    }

    @Test func aQueryOfSeveralWordsIsFittedToTheNameAsAWhole() throws {
        let inside = book.addCheese(named: "Abrie de Meaux")
        let beginning = book.addCheese(named: "Brie de Meaux")
        let word = book.addCheese(named: "Vrai Brie de Meaux")
        let apart = book.addCheese(named: "A Brie from the town de Meaux")
        let whole = book.addCheese(named: "brie de")

        #expect(try search("brie de").map(\.cheese) == [whole, beginning, word, inside, apart])
    }

    @Test func aNameThatFitsBetterLaterOnIsRankedByItsBestFit() throws {
        let inside = book.addCheese(named: "Aubrieville")
        let later = book.addCheese(named: "Zubrie Brie")
        #expect(try book.snapshot().cheeses == [inside, later])
        #expect(try search("brie").map(\.cheese) == [later, inside])
    }

    // MARK: Marks that make another letter

    @Test(arguments: [
        ("Майский", ["май", "ма", "майский"], ["маи", "маискии"]),
        ("がんこ", ["が", "がん", "んこ"], ["か", "かんこ"]),
        ("Копчёный", ["копчёный", "копч", "ёный"], ["копче", "копченый"]),
    ])
    func aLetterIsNotFoundWhereAMarkMakesItAnother(name: String, found: [String], notFound: [String]) throws {
        let cheese = book.addCheese(named: name)
        let index = try SearchIndex(book.snapshot())
        for query in found {
            #expect(index.results(for: query).map(\.cheese) == [cheese], "\(query)")
        }
        for query in notFound {
            #expect(index.results(for: query).isEmpty, "\(query)")
        }
    }

    /// A word is found while it is still being typed.
    @Test(arguments: [
        ("ชีสไทย", ["ช", "ชี", "ชีส", "ไทย"]),
        ("पनीर", ["प", "पन", "पनी", "पनीर"]),
        ("Brie \u{2764}\u{FE0F}", ["\u{2764}", "\u{2764}\u{FE0F}"]),
        ("Сыр я\u{20DD}", ["я", "я\u{20DD}"]),
        ("한국 치즈", ["\u{314E}", "하", "한", "한국", "치"]),
    ])
    func aMarkThatMakesNoLetterWithTheOneBeforeItDoesNotStopAMatch(name: String, found: [String]) throws {
        let cheese = book.addCheese(named: name)
        let index = try SearchIndex(book.snapshot())
        for query in found {
            #expect(index.results(for: query).map(\.cheese) == [cheese], "\(query)")
        }
    }

    @Test func aLetterIsStillFoundFurtherOnWhereNoMarkFollowsIt() throws {
        let cheese = book.addCheese(named: "Майский маис")
        let results = try search("маи")
        #expect(results.map(\.cheese) == [cheese])
        // A mark on a Latin letter is an accent, and is still ignored.
        let comte = book.addCheese(named: "Comte\u{0301}")
        #expect(try search("comte").map(\.cheese) == [comte])
        #expect(try search("comt").map(\.cheese) == [comte])
    }

    // MARK: Kinds this version does not know

    @Test func aValueOfAKindThisVersionDoesNotKnowIsNeitherShownNorSearched() throws {
        let cheese = book.addCheese(named: "Tomme")
        let known = try testBook.addValue(kindKey: "texture", named: "Washed firm", tickedOn: cheese)
        let unknown = testBook.insert(AttributeValue(kindKey: "rind", name: "Washed rind"))
        cheese.attributeValues = (cheese.attributeValues ?? []) + [unknown]

        let snapshot = try book.snapshot()
        #expect(snapshot.values(tickedOn: cheese) == [known])
        let index = try SearchIndex(snapshot)
        #expect(index.results(for: "washed").map(\.matches) == [[.attribute(known)]])
        #expect(index.results(for: "rind").isEmpty)
    }

    // MARK: Which place is named

    @Test func ofSeveralRecipesThatHoldTheWordTheFirstInNameOrderIsNamed() throws {
        let cheese = book.addCheese(named: "Reblochon")
        let tartiflette = try testBook.addRecipe(named: "Tartiflette", kind: .dish, for: cheese)
        tartiflette.changeSteps(to: "Fry the lardons.")
        let aligot = try testBook.addRecipe(named: "Aligot", kind: .dish, for: cheese)
        aligot.changeIngredients(to: "lardons, potatoes")
        let zebra = try testBook.addRecipe(named: "Zebra lardons", kind: .dish, for: cheese)
        _ = zebra
        let plain = try testBook.addRecipe(named: "Aardvark", kind: .dish, for: cheese)
        _ = plain

        #expect(try search("lardons").map(\.matches) == [[.recipe(aligot)]])
        #expect(try search("lardons fry").map(\.matches) == [[.recipe(aligot), .recipe(tartiflette)]])
    }

    @Test func aTastingIsNamedBeforeAJournalEntryAndTheNewestEntryBeforeAnOlderOne() throws {
        let cheese = book.addCheese(named: "Tomme")
        let batch = try testBook.addBatch(to: cheese)
        let older = try book.addJournalEntry(to: batch, on: day("2026-10-01"))
        older.text = "smoky cellar"
        let newest = try book.addJournalEntry(to: batch, on: day("2026-10-03"))
        newest.text = "Cellar turned, smoky"
        let middle = try book.addJournalEntry(to: batch, on: day("2026-10-02"))
        middle.text = "cellar"
        let tasting = try book.addTasting(to: cheese, on: day("2026-09-30"))
        tasting.notes = "smoky"

        #expect(try search("cellar").map(\.matches) == [[.journalEntry(newest)]])
        #expect(try search("smoky").map(\.matches) == [[.tasting(tasting)]])
        #expect(try search("smoky cellar").map(\.matches) == [[.tasting(tasting), .journalEntry(newest)]])
    }
}
