import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

/// What the Recipes screen lists, in which order, and what it lets the reader change.
struct RecipeListTests {
    private let testBook: TestBook
    private var book: Book { testBook.book }

    init() throws {
        testBook = try TestBook()
    }

    private func recipe(
        _ name: String,
        _ kind: RecipeKind,
        added seconds: TimeInterval,
        _ identifier: UUID = UUID()
    ) -> Recipe {
        testBook.insert(
            Recipe(
                name: name, kind: kind, recordIdentifier: identifier, createdDate: moment(seconds))
        )
    }

    // MARK: Order

    @Test func eachOrderPutsTheRecipesTheSameWayHoweverTheyCome() {
        let gougeres = recipe("Gougères", .dish, added: 1)
        let tomme = recipe("Alpine tomme", .make, added: 2)
        let eclair = recipe("Éclair", .dish, added: 3)
        let unnamed = recipe("", .dish, added: 4)
        let curd = recipe("curd", .make, added: 5)
        let all = [gougeres, tomme, eclair, unnamed, curd]
        for given in permutations(of: all) {
            #expect(RecipeOrder.name.sorted(given) == [tomme, curd, eclair, gougeres, unnamed])
            #expect(RecipeOrder.dateAdded.sorted(given) == [curd, unnamed, eclair, tomme, gougeres])
            #expect(RecipeOrder.kind.sorted(given) == [eclair, gougeres, unnamed, tomme, curd])
        }
    }

    /// Two devices, or one import, can add two in the same moment.
    @Test func twoOfOneNameAndDateKeepTheirPlacesInEveryOrder() throws {
        let identifiers = try [1, 2, 3].map {
            try #require(UUID(uuidString: "00000000-0000-0000-0000-00000000000\($0)"))
        }
        let fondues = identifiers.map { recipe("Fondue", .dish, added: 1, $0) }
        for order in RecipeOrder.allCases {
            for given in permutations(of: fondues) { #expect(order.sorted(given) == fondues) }
        }
    }

    @Test func theFilterShowsTheKindItNames() {
        let fondue = recipe("Fondue", .dish, added: 1)
        let tomme = recipe("Alpine tomme", .make, added: 2)
        func shown(_ filter: RecipeFilter) -> [Recipe] { [fondue, tomme].filter(filter.shows) }
        #expect(shown(.all) == [fondue, tomme])
        #expect(shown(.dishes) == [fondue])
        #expect(shown(.makes) == [tomme])
    }

    @Test func aRecipeOfAKindNotKnownHereComesLastAndIsShownOnlyUnderAll() throws {
        try withTemporaryFolder { folder in
            let address = folder.appending(path: "Book.store")
            let row: [String: any Sendable] = [
                "name": "Ayran", "kindKey": "drink",
                "recordIdentifier": UUID(), "createdDate": moment(1),
            ]
            try writeStore(at: address, holding: [StoreRow(Recipe.self, row)])
            let container = try BookContainer.make(at: .onDisk(address), sync: .off)
            let context = ModelContext(container)
            let book = Book(context: context)
            try book.addRecipe(named: "Tomme", kind: .make)
            try book.addRecipe(named: "Zwiebelkuchen", kind: .dish)
            let recipes = try book.snapshot().recipes
            #expect(RecipeOrder.kind.sorted(recipes).map(\.name) == ["Zwiebelkuchen", "Tomme", "Ayran"])
            #expect(recipes.filter(RecipeFilter.all.shows).count == 3)
            for filter in [RecipeFilter.dishes, .makes] {
                #expect(!recipes.filter(filter.shows).contains { $0.name == "Ayran" })
            }
        }
    }

    // MARK: Links

    @Test func aRecipeLinkedTwiceIsListedOnceAndTakenOffOneCheeseStaysOnTheOther() throws {
        let comte = book.addCheese(named: "Comté")
        let gruyere = book.addCheese(named: "Gruyère")
        let fondue = try book.addRecipe(named: "Fondue", kind: .dish, for: comte)
        for _ in 0..<2 { try book.link(fondue, to: gruyere) }
        var snapshot = try book.snapshot()
        #expect(snapshot.recipes(of: gruyere) == [fondue])
        #expect(snapshot.cheeses(of: fondue) == [comte, gruyere])

        try book.unlink(fondue, from: comte)
        snapshot = try book.snapshot()
        #expect(snapshot.recipes(of: comte).isEmpty)
        #expect(snapshot.recipes(of: gruyere) == [fondue])
        #expect(snapshot.recipes == [fondue])
    }

    @Test func onlyRecipesTheCheeseDoesNotHaveCanBeLinked() throws {
        let comte = book.addCheese(named: "Comté")
        let brie = book.addCheese(named: "Brie")
        let tart = try book.addRecipe(named: "Tart", kind: .dish, for: brie)
        let creme = try book.addRecipe(named: "Crème", kind: .dish)
        try book.addRecipe(named: "Fondue", kind: .dish, for: comte)
        let deleted = try book.addRecipe(named: "Soup", kind: .dish, for: brie)
        try book.delete(deleted)
        #expect(try book.snapshot().recipes(notOf: comte).holding("") == [creme, tart])

        for recipe in [tart, creme] { try book.link(recipe, to: comte) }
        #expect(try book.snapshot().recipes(notOf: comte).isEmpty)
    }

    @Test func aListIsNarrowedToTheNamesThatHoldTheText() throws {
        let names = ["Gruyère", "Comté", "", "Brie de Meaux", "Brie de Melun"]
        for name in names { book.addCheese(named: name) }
        let list = try book.snapshot().cheesesByName
        func found(_ typed: String) -> [String] { list.holding(typed).map(\.name) }
        #expect(found("") == ["Brie de Meaux", "Brie de Melun", "Comté", "Gruyère", ""])
        #expect(found("BRIE") == ["Brie de Meaux", "Brie de Melun"])
        #expect(found(" yere ") == ["Gruyère"])
        #expect(found("  ").count == names.count)
        #expect(found("edam").isEmpty)
    }

    // MARK: Deleting

    @Test func aDeletedRecipeIsInDeletedAndOnNoCheese() throws {
        let cheeses = ["Comté", "Gruyère"].map { book.addCheese(named: $0) }
        let fondue = try book.addRecipe(named: "Fondue", kind: .dish, for: cheeses[0])
        try book.link(fondue, to: cheeses[1])
        try book.delete(fondue)
        var snapshot = try book.snapshot()
        #expect(snapshot.deletedRecipes == [fondue])
        #expect(snapshot.recipes.isEmpty)
        for cheese in cheeses { #expect(snapshot.recipes(of: cheese).isEmpty) }

        try book.restore(fondue)
        snapshot = try book.snapshot()
        for cheese in cheeses { #expect(snapshot.recipes(of: cheese) == [fondue]) }
    }

    // MARK: Kind

    /// What a screen says before the choice is pressed is what the press would come to.
    @Test func aKindThatWouldBeRefusedIsKnownBeforehand() throws {
        let cheese = book.addCheese()
        let make = try book.addRecipe(named: "Tomme", kind: .make)
        func problem(_ kind: RecipeKind) throws -> BookError? {
            try book.snapshot().problem(withChangingKindOf: make, to: kind)
        }
        #expect(try problem(.dish) == nil)

        let batches = try (0..<2).map { _ in try testBook.addBatch(to: cheese, following: make) }
        let refusal = try #require(try problem(.dish))
        #expect(refusal == .batchesFollowRecipe(2))
        #expect(throws: refusal) { try book.changeKind(of: make, to: .dish) }
        #expect(try problem(.make) == nil)

        for batch in batches { try book.setRecipe(nil, followedBy: batch) }
        #expect(try problem(.dish) == nil)
        try book.changeKind(of: make, to: .dish)
        #expect(make.kind == .dish)
    }
}
