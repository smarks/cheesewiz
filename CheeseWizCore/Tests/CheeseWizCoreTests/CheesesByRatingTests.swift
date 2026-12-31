import Foundation
import Testing

@testable import CheeseWizCore

/// The lists of Home. `ContentsTests` has the order of the ratings, which they share.
struct CheesesByRatingTests {
    let testBook: TestBook
    let book: Book

    init() throws {
        testBook = try TestBook()
        book = testBook.book
    }

    @Test func theRatedCheesesAreInTheOrderOfContentsWithWhatTheirTastingsAddUpTo() throws {
        let (early, late) = (try day("2026-10-03"), try day("2026-11-20"))
        let comte = book.addCheese(named: "Comté")
        try testBook.addTasting(to: comte, rated: .five, on: early)
        try testBook.addTasting(to: comte, rated: .four, on: early)
        try testBook.addTasting(to: comte, on: late)
        try testBook.addTasting(to: book.addCheese(named: "Brie"), rated: .three, on: early)
        try testBook.addTasting(to: book.addCheese(named: "Stilton"), rated: .three, on: late)
        try testBook.addTasting(to: book.addCheese(named: "Époisses"), rated: .five, on: early)

        let snapshot = try book.snapshot()
        let rated = try snapshot.cheesesByRating().rated
        #expect(rated.map(\.cheese.name) == ["Époisses", "Comté", "Stilton", "Brie"])
        #expect(rated.map(\.averageRating.stars) == [5, 4.5, 3, 3])
        #expect(rated.map(\.tastingCount) == [1, 3, 1, 1])
        #expect(rated.map(\.lastTasted) == [early, late, late, early])
        let inContents = try snapshot.contents(groupedBy: .rating).flatMap(\.rows)
        #expect(rated.map(\.cheese) == inContents.map(\.cheese))
    }

    @Test func ofTheCheesesNotRatedThoseTastedComeFirst() throws {
        for name in ["Feta", "Cheddar"] { book.addCheese(named: name) }
        for (name, date) in [("Gouda", "2026-10-03"), ("Munster", "2026-11-20")] {
            try testBook.addTasting(to: book.addCheese(named: name), on: day(date))
        }
        #expect(try book.snapshot().cheesesByRating().rated.isEmpty)
        try testBook.addTasting(to: book.addCheese(named: "Brie"), rated: .one)

        let notRated = try book.snapshot().cheesesByRating().notRated
        #expect(notRated.map(\.cheese.name) == ["Munster", "Gouda", "Cheddar", "Feta"])
        #expect(notRated.map(\.isTasted) == [true, true, false, false])
    }

    @Test func theTastedAndTheMadeAreCountedWhetherRatedOrNot() throws {
        let rated = book.addCheese(named: "Rated and made")
        try testBook.addTasting(to: rated, rated: .four)
        for _ in 1...2 { _ = try testBook.addBatch(to: rated) }
        try testBook.addTasting(to: book.addCheese(named: "Tasted"))
        _ = try testBook.addBatch(to: book.addCheese(named: "Made"))
        book.addCheese(named: "Neither")

        let lists = try book.snapshot().cheesesByRating()
        #expect(lists.tastedCount == 2)
        #expect(lists.madeCount == 2)
    }

    @Test func theLatestTastingsOfTheWholeBookAreTheNewestUpToTheCount() throws {
        let brie = book.addCheese(named: "Brie")
        let comte = book.addCheese(named: "Comté")
        for (cheese, date) in [
            (brie, "2026-10-03"), (comte, "2026-12-24"), (brie, "2026-12-21"), (comte, "2026-11-02"),
        ] {
            try testBook.addTasting(to: cheese, on: day(date))
        }
        let newest = try ["2026-12-24", "2026-12-21", "2026-11-02", "2026-10-03"].map(day)
        let snapshot = try book.snapshot()
        #expect(try snapshot.latestTastings(atMost: 3).map(\.day) == Array(newest.prefix(3)))
        #expect(try snapshot.latestTastings(atMost: 5).map(\.day) == newest)
        #expect(try snapshot.latestTastings(atMost: 5).map(\.cheese) == [comte, brie, comte, brie])
    }

    @Test func aDeletedCheeseIsInNoneOfTheLists() throws {
        try testBook.addTasting(to: book.addCheese(named: "Standing"), rated: .two)
        let deleted = book.addCheese(named: "Deleted and rated")
        try testBook.addTasting(to: deleted, rated: .five)
        let unrated = book.addCheese(named: "Deleted and tasted")
        try testBook.addTasting(to: unrated)
        let untasted = book.addCheese(named: "Deleted")
        for cheese in [deleted, unrated, untasted] { try book.delete(cheese) }

        let snapshot = try book.snapshot()
        let lists = try snapshot.cheesesByRating()
        #expect(lists.rated.map(\.cheese.name) == ["Standing"])
        #expect(lists.notRated.isEmpty)
        #expect(try snapshot.latestTastings(atMost: 5).map(\.cheese?.name) == ["Standing"])
        #expect(try snapshot.contents(groupedBy: .rating).flatMap(\.rows).count == 1)

        try book.restore(deleted)
        let restored = try book.snapshot().cheesesByRating().rated
        #expect(restored.map(\.cheese.name) == ["Deleted and rated", "Standing"])
    }
}
