import Testing

@testable import CheeseWizCore

/// The cheeses Home offers while nothing is rated.
struct FamiliarCheesesTests {
    let testBook: TestBook
    let book: Book

    init() throws {
        testBook = try TestBook()
        book = testBook.book
    }

    @Test func theBundledListNamesSixStarterCheesesOnceEach() throws {
        let starters = try StarterSet.bundled().cheeses
        let keys = try FamiliarCheeses.bundled().keys
        #expect(keys.count == 6)
        #expect(Set(keys).count == keys.count)
        #expect(Set(keys).isSubset(of: starters.map(\.key)))
    }

    @Test func aNewBookOffersTheListInItsOwnOrder() throws {
        try book.seed(StarterContent(set: .bundled(), photos: .none))
        #expect(
            try offered(from: .bundled()) == [
                "Cheddar", "Brie de Meaux", "Mozzarella di Bufala Campana", "Parmigiano Reggiano",
                "Gouda", "Feta",
            ]
        )
    }

    @Test func theReadersOwnComeFirstAndTheFirstPagesStandInForTheDeleted() throws {
        for (key, name) in [
            ("cheese.gouda", "Gouda"), ("cheese.feta", "Feta"), ("cheese.comte", "Comté"),
            ("cheese.edam", "Edam"),
        ] {
            try testBook.starterCheese(key, named: name)
        }
        let familiar = FamiliarCheeses(
            keys: try ["cheese.gouda", "cheese.stilton", "cheese.feta"].map {
                try StarterKey($0)
            }
        )
        #expect(try offered(from: familiar) == ["Gouda", "Feta", "Comté"])

        let feta = try #require(try book.snapshot().cheeses.first { $0.name == "Feta" })
        try book.delete(feta)
        #expect(try offered(from: familiar) == ["Gouda", "Comté", "Edam"])

        for name in ["Zamorano", "Abondance"] { book.addCheese(named: name) }
        #expect(try offered(from: familiar) == ["Abondance", "Zamorano", "Gouda"])
        for name in ["Mimolette", "Munster"] { book.addCheese(named: name) }
        #expect(try offered(from: familiar) == ["Abondance", "Mimolette", "Munster"])
    }

    @Test func aBookWithFewerPagesOffersThemAll() throws {
        let familiar = try FamiliarCheeses.bundled()
        #expect(try offered(from: familiar).isEmpty)
        book.addCheese(named: "Brie")
        #expect(try offered(from: familiar) == ["Brie"])
    }

    private func offered(from familiar: FamiliarCheeses) throws -> [String] {
        try book.snapshot().cheesesToRateFirst(from: familiar).map(\.name)
    }
}
