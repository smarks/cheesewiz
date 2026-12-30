import CheeseWizCore
import Foundation
import Testing

@testable import CheeseWiz

/// What the search screens make of the core's results. `SearchOnMacTests` has what is drawn.
@MainActor
struct SearchScreenTests {
    /// The index reads the names, so one made for each letter would find the name while it is
    /// still being typed.
    @Test func resultsFollowTheCurrentBookAfterARename() throws {
        let book = try TestOpenBook(cheeses: "Brie", "Comté").book
        let brie = try #require(book.lastPage)
        #expect(try book.found("brie") == ["Brie"])
        book.rename(brie, to: "Zamorano")
        #expect(try book.found("zamorano") == [])
        book.saveEdits()
        #expect(try book.found("zamorano") == ["Zamorano"])
        #expect(try book.found("brie") == [])
    }

    @Test func aRowSaysWhereEachWordWasFound() throws {
        let test = try TestOpenBook(cheeses: "Comté")
        let book = test.book
        let comte = try #require(book.lastPage)
        for (key, name) in [("category", "Pressed"), ("tag", "holiday")] {
            let kind = try #require(book.kinds.kind(forKey: key))
            book.change { try $0.tick($0.value(ofKind: kind, named: name), on: comte) }
        }
        let about = """
            A big wheel of raw milk from cows that graze in the mountains all summer, turned \
            and rubbed for eight months or more in the cellars of the Jura.
            """
        let notes = """
            Butter and hay at first, then toasted bread,
            and a long, warm finish that ends in walnut.
            """
        book.changeAbout(comte, to: about)
        book.change { _ = try $0.addRecipe(named: "Fondue", kind: .dish, for: comte) }
        book.change { try $0.addTasting(to: comte).notes = notes }
        book.change { try $0.addJournalEntry(to: $0.addBatch(to: comte)).text = "Rind forming." }

        let matched = [
            "comte": "matched: name",
            "pressed holiday": "matched: tag; category",
            "jura": "matched: description",
            "FONDUE comte": "matched: name; recipe Fondue",
            "walnut": """
                matched: tasting note “…toasted bread, and a long, warm finish that ends in \
                walnut.”
                """,
            "rind": "matched: journal “Rind forming.”",
        ]
        for (query, expected) in matched {
            let result = try #require(book.reading.searchResults(for: query).get().first)
            let words = SearchWords(result: result, query: query, kinds: book.kinds)
            #expect(words.matched == expected)
            // Around the word when it was found there.
            #expect(words.description.hasPrefix("A big wheel") == (query != "jura"))
            #expect(words.description.hasSuffix("of the Jura.") == (query == "jura"))
        }
    }

    @Test(arguments: [
        ("two", "one two three four…"),
        ("SÉVEN", "…six seven eight nine…"),
        ("nowhere ten", "…eight nine ten"),
        ("nowhere", "one two three four…"),
        ("", "one two three four…"),
    ])
    func anExcerptHoldsTheWordAndBreaksBetweenWords(query: String, expected: String) {
        let text = "one two  three\nfour five six seven eight nine ten"
        #expect(text.excerpt(around: query, length: 20) == expected)
        let whole = "one two three four five six seven eight nine ten"
        #expect(text.excerpt(around: query, length: 60) == whole)
    }

    @Test func thePickGoesFromTheFirstRowAndStopsAtEitherEnd() throws {
        let book = try TestOpenBook(cheeses: "Tomme A", "Tomme B", "Tomme C").book
        let search = Search()
        search.query = "tomme"
        let results = try #require(book.results(of: search)).get()
        func picked(after rows: Int) -> String? {
            search.movePick(by: rows, in: results)
            return search.pickedCheese(in: results)?.name
        }
        #expect([0, -1, 1, 1, 1, -1].map(picked) == [
            "Tomme A", "Tomme A", "Tomme B", "Tomme C", "Tomme C", "Tomme B",
        ])
        // Another letter makes another list, which begins at its first row.
        search.query = "tomm"
        #expect(search.pickedCheese(in: results)?.name == "Tomme A")
        // So does a list that the picked cheese has gone from.
        _ = picked(after: 2)
        #expect(search.pickedCheese(in: results.dropLast())?.name == "Tomme A")
        #expect(search.pickedCheese(in: []) == nil)
    }
}

extension OpenBook {
    fileprivate func found(_ query: String) throws -> [String] {
        try reading.searchResults(for: query).get().map(\.cheese.name)
    }
}
