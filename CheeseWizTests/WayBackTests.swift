import CheeseWizCore
import Foundation
import Testing

@testable import CheeseWiz

/// Where Back leads from each way into a page or a screen, and what it is called.
@MainActor
struct WayBackTests {
    private let test: TestOpenBook
    private var book: OpenBook { test.book }
    private let brie: Cheese
    private let comte: Cheese
    private let edam: Cheese

    init() throws {
        test = try TestOpenBook(cheeses: "Brie", "Comté", "Edam", opensAtPage: false)
        let cheeses = test.book.snapshot.cheeses
        (brie, comte, edam) = (cheeses[0], cheeses[1], cheeses[2])
    }

    /// Presses Back until there is none, and says where it led each time.
    private func waysBack() -> [String] {
        var names: [String] = []
        while let back = book.screens.last.map(book.wayBack(from:)) ?? book.wayBack {
            back.go()
            #expect(Stop(place: book.place, screens: book.screens).title == back.name)
            names.append(back.name)
            if names.count == 20 { break }
        }
        return names
    }

    // MARK: Ways in

    @Test func homeIsTheFirstScreenAndHasNoBack() {
        #expect(book.wayBack == nil)
        book.goBack()
        #expect(book.place == .home)
    }

    @Test func aPageOpenedFromHomeLeadsBackThere() {
        book.turn(to: comte)
        #expect(waysBack() == ["Home"])
        // By Continue.
        book.returnToLastPage()
        #expect(waysBack() == ["Home"])
    }

    /// Its Back is still there to press while the screen slides away.
    @Test func backPressedTwiceClosesOneScreen() {
        book.openContents()
        book.turn(to: comte)
        let screens = [Screen.tastings(comte), .settings]
        screens.forEach(book.open)
        let back = book.wayBack(from: .settings)
        back.go()
        back.go()
        #expect(book.screens == [screens[0]])
        let last = book.wayBack(from: screens[0])
        last.go()
        last.go()
        #expect(book.screens.isEmpty)
        #expect(book.place == .page(comte))
    }

    @Test func aPageOpenedFromContentsOrTheAtlasLeadsBackToItAsItWas() {
        for layout in ContentsArrangement.Layout.allCases {
            book.openContents(arranged: ContentsArrangement(layout: layout, filter: .notYetTried))
            book.turn(to: edam)
            #expect(book.wayBack?.name == "Contents")
            // A tag on the page arranges Contents by its kind.
            book.openContents(arranged: ContentsArrangement(grouping: .rating))
            #expect(book.wayBack?.name == "Edam")
            book.goBack()
            #expect(book.place == .page(edam))
            #expect(book.contents.grouping == .rating)
            book.goBack()
            #expect(book.place == .contents)
            #expect(book.contentsLayout == layout)
            #expect(book.contents.grouping == .alphabetical)
            #expect(book.contents.filter == .notYetTried)
            #expect(waysBack() == ["Home"])
        }
    }

    @Test func aPageFoundByASearchLeadsBackToThePageSearchedFrom() {
        let search = Search()
        book.turn(to: brie)
        search.query = "edam"
        book.turn(to: edam, ending: search)
        #expect(waysBack() == ["Brie", "Home"])

        // The page itself was found, so nothing is left.
        book.turn(to: brie)
        search.query = "brie"
        book.turn(to: brie, ending: search)
        #expect(waysBack() == ["Home"])
    }

    @Test func aPageOpenedFromARecipeLeadsBackToTheRecipeAndTheScreensUnderIt() throws {
        let recipe = try #require(book.change { try $0.addRecipe(kind: .dish, for: comte) })
        recipe.rename(to: "Fondue")
        book.turn(to: brie)
        book.turn(to: comte)
        book.open(.recipes(comte))
        book.open(.recipe(recipe))
        book.turn(to: edam)
        #expect(book.screens.isEmpty)
        #expect(waysBack() == ["Fondue", "Recipes · Comté", "Comté", "Brie", "Home"])
    }

    @Test func aNewCheeseLeadsBackToWhereItWasAsked() {
        book.turn(to: brie)
        book.addCheese()
        #expect(waysBack() == ["Brie", "Home"])
        #expect(book.cheeseAwaitingName == nil)
    }

    @Test func eachScreenLeadsBackToTheOneUnderItByName() throws {
        let batch = try #require(book.change { try $0.addBatch(to: comte) })
        let recipe = try #require(book.change { try $0.addRecipe(kind: .make, for: comte) })
        recipe.rename(to: "Wheel")
        let day = batch.dayMade.formatted()
        // A tasting on Home.
        book.open(.tastings(comte))
        #expect(waysBack() == ["Home"])

        book.openContents()
        for screen in [Screen.deleted, .settings] { book.open(screen) }
        #expect(waysBack() == ["Deleted", "Contents", "Home"])

        book.turn(to: comte)
        for screen in [Screen.makes(comte), .batch(batch), .recipe(recipe), .photosOfRecipe(recipe)] {
            book.open(screen)
        }
        #expect(waysBack() == ["Wheel", "Batch of \(day)", "Makes · Comté", "Comté", "Home"])

        for (screen, title) in [
            (Screen.photosOfCheese(comte), "Photos of Comté"),
            (.photosOfRecipe(recipe), "Photos of Wheel"), (.tastings(comte), "Tastings · Comté"),
            (.settings, "Settings"),
        ] {
            #expect(screen.title == title)
        }
    }

    /// Its bar is seen until it has slid away.
    @Test func aScreenJustClosedStillNamesTheOneUnderIt() {
        book.turn(to: comte)
        book.open(.tastings(comte))
        book.open(.photosOfCheese(comte))
        book.goBack()
        #expect(book.wayBack(from: .photosOfCheese(comte)).name == "Tastings · Comté")
    }

    // MARK: Home, and the arrows

    @Test func homeLeavesNothingToGoBackTo() {
        book.openContents()
        book.turn(to: comte)
        book.open(.tastings(comte))
        book.openHome()
        #expect(book.place == .home)
        #expect(book.screens.isEmpty)
        #expect(book.wayBack == nil)
    }

    @Test func turningPagesIsNoStepOnTheWayBack() {
        book.openContents()
        book.turn(to: brie)
        book.turnPage(.next)
        book.turnPage(.next)
        #expect(book.place == .page(edam))
        #expect(waysBack() == ["Contents", "Home"])
    }

    /// Back would lead to the page that is open already.
    @Test func backPassesOverThePageTheArrowsHaveLedRoundTo() {
        book.openContents()
        book.turn(to: brie)
        book.turn(to: comte)
        book.turnPage(.previous)
        #expect(book.place == .page(brie))
        #expect(book.wayBack?.name == "Contents")
        book.turnPage(.next)
        #expect(waysBack() == ["Brie", "Contents", "Home"])
    }

    // MARK: What has gone meanwhile

    @Test func backPassesOverADeletedPageAndTheScreensOnIt() {
        book.turn(to: brie)
        book.open(.tastings(brie))
        book.turn(to: comte)
        book.turn(to: brie)
        book.delete(brie)
        #expect(book.place == .page(comte))
        #expect(waysBack() == ["Home"])
    }

    @Test func theLastPageDeletedLeavesContentsWithTheWayHome() throws {
        for cheese in [comte, edam] { book.change { try $0.delete(cheese) } }
        book.openContents()
        book.turn(to: brie)
        book.delete(brie)
        #expect(book.place == .contents)
        #expect(waysBack() == ["Home"])
    }

    @Test func backPassesOverADeletedRecipe() throws {
        let recipe = try #require(book.change { try $0.addRecipe(kind: .dish, for: comte) })
        book.turn(to: comte)
        book.open(.recipes(comte))
        book.open(.recipe(recipe))
        book.turn(to: comte)
        book.open(.recipe(recipe))
        book.delete(recipe)
        #expect(waysBack() == ["Recipes · Comté", "Comté", "Home"])
    }

    /// A batch is gone for good, and a record that is gone cannot be read.
    @Test func backPassesOverADeletedBatch() throws {
        let batch = try #require(book.change { try $0.addBatch(to: comte) })
        let recipe = try #require(book.change { try $0.addRecipe(kind: .make, for: comte) })
        recipe.rename(to: "Wheel")
        book.turn(to: comte)
        for screen in [Screen.makes(comte), .batch(batch), .recipe(recipe)] { book.open(screen) }
        book.turn(to: comte)
        for screen in [Screen.makes(comte), .batch(batch)] { book.open(screen) }
        book.delete(batch)
        #expect(book.snapshot.batches(of: comte).isEmpty)
        #expect(waysBack() == ["Comté", "Wheel", "Makes · Comté", "Comté", "Home"])
    }

    // MARK: What is being typed

    @Test(arguments: [false, true]) func bothButtonsSaveWhatIsBeingTyped(goesHome: Bool) throws {
        let kind = try #require(book.kinds.all.first { $0.entry == .typed })
        book.turn(to: comte)
        book.rename(comte, to: "Beaufort")
        book.typeTag("alpine", ofKind: kind, on: comte)
        if goesHome { book.openHome() } else { book.goBack() }
        #expect(book.place == .home)
        #expect(try test.savedNames() == ["Beaufort", "Brie", "Edam"])
        #expect(book.snapshot.values(tickedOn: comte).map(\.name) == ["alpine"])

        let tasting = try #require(book.change { try $0.addTasting(to: comte) })
        book.open(.tastings(comte))
        tasting.notes = "Nutty"
        #expect(book.hasUnsavedEdits)
        if goesHome { book.openHome() } else { book.goBack() }
        #expect(!book.hasUnsavedEdits)
        #expect(book.troubles.isEmpty)
    }
}
