import Foundation
import Testing

@testable import CheeseWizCore

struct ContentsTests {
    let testBook: TestBook
    let book: Book

    init() throws {
        testBook = try TestBook()
        book = testBook.book
    }

    /// Contents as text: each heading with the names under it.
    private func outline(
        _ grouping: ContentsGrouping,
        showing filter: ContentsFilter = .all
    ) throws -> [String] {
        try book.snapshot().contents(groupedBy: grouping, showing: filter).map { group in
            let heading =
                switch group.heading {
                case .letter(let letter): letter
                case .value(let value): value.name
                case .stars(let stars): "\(stars)*"
                case .unrated: "(unrated)"
                case .none: "(none)"
                }
            return heading + ": " + group.rows.map(\.cheese.name).joined(separator: ", ")
        }
    }

    @Test func byLetterEachCheeseIsUnderTheFirstLetterOfItsFoldedName() throws {
        for name in ["Zamorano", "époisses", "Brie de Meaux", "Ädelost", "brie", "Emmental", "Œuf", "чеддер"] {
            book.addCheese(named: name)
        }
        #expect(try outline(.alphabetical) == [
            "A: Ädelost", "B: brie, Brie de Meaux", "E: Emmental, époisses", "O: Œuf", "Z: Zamorano",
            "Ч: чеддер",
        ])
    }

    @Test func aHeadingKeepsSomeOfItsCheesesInTheirOrderAndGoesWithTheLast() throws {
        for name in ["Brie", "Brebis", "Burrata", "Comté"] { book.addCheese(named: name) }
        let kept = try book.snapshot().contents(groupedBy: .alphabetical).map { group in
            group.keeping { $0.name.hasSuffix("a") || $0.name.hasSuffix("s") }
        }
        #expect(kept.map { $0?.rows.map(\.cheese.name) } == [["Brebis", "Burrata"], nil])
        #expect(kept.first??.heading == .letter("B"))
    }

    @Test func namesThatBeginWithNoLetterAndCheesesNotYetNamedComeLastUnderOneHeading() throws {
        for name in ["Brie", "", "4 Pepper", "🧀", "Zamorano", "  "] { book.addCheese(named: name) }
        let lines = try outline(.alphabetical)
        #expect(lines.prefix(2) == ["B: Brie", "Z: Zamorano"])
        #expect(lines.count == 3)
        let last = try #require(try book.snapshot().contents(groupedBy: .alphabetical).last)
        #expect(last.heading == ContentsHeading.none)
        #expect(Set(last.rows.map(\.cheese.name)) == ["", "4 Pepper", "🧀", "  "])
    }

    @Test func byAKindACheeseIsUnderEachOfItsValuesAndOneWithNoneComesLast() throws {
        let comte = book.addCheese(named: "Comté")
        let brie = book.addCheese(named: "Brie")
        let feta = book.addCheese(named: "Feta")
        book.addCheese(named: "Unknown")
        book.addCheese(named: "Another unknown")
        // First in page order, with the value last in name order.
        let aarts = book.addCheese(named: "Aarts")
        for (cheese, milks) in [
            (comte, ["Cow"]), (brie, ["cow"]), (feta, ["Sheep", "Goat", "cow"]), (aarts, ["Yak"]),
        ] {
            for milk in milks { _ = try testBook.addValue(kindKey: "milk", named: milk, tickedOn: cheese) }
        }
        _ = try testBook.addValue(kindKey: "tag", named: "Alpine", tickedOn: comte)
        // A value no cheese shows has no heading.
        _ = try book.value(ofKind: testBook.kind("milk"), named: "Buffalo")

        #expect(try outline(.kind(testBook.kind("milk"))) == [
            "Cow: Brie, Comté, Feta", "Goat: Feta", "Sheep: Feta", "Yak: Aarts",
            "(none): Another unknown, Unknown",
        ])
        #expect(try outline(.kind(testBook.kind("tag"))) == [
            "Alpine: Comté", "(none): Aarts, Another unknown, Brie, Feta, Unknown",
        ])
        #expect(try outline(.kind(testBook.kind("texture"))) == [
            "(none): Aarts, Another unknown, Brie, Comté, Feta, Unknown"
        ])
    }

    @Test func headingsAreInNameOrder() throws {
        let cheese = book.addCheese(named: "Everything")
        for tag in ["smoked", "Alpine", "élevage", "Washed rind", "blue", "Zesty", "fresh", "Holiday"] {
            _ = try testBook.addValue(kindKey: "tag", named: tag, tickedOn: cheese)
        }
        #expect(try outline(.kind(testBook.kind("tag"))).map { $0.prefix { $0 != ":" } } == [
            "Alpine", "blue", "élevage", "fresh", "Holiday", "smoked", "Washed rind", "Zesty",
        ])
    }

    @Test func aTickOnAFoldedCopyPutsTheCheeseUnderTheKeeperAndADeletedValueUnderNone() throws {
        let milk = try testBook.kind("milk")
        let comte = book.addCheese(named: "Comté")
        let brie = book.addCheese(named: "Brie")
        let keeper = testBook.insert(AttributeValue(kindKey: "milk", name: "Cow"))
        let copy = testBook.insert(AttributeValue(kindKey: "milk", name: "Vache"))
        copy.mergedIntoIdentifier = keeper.recordIdentifier
        comte.attributeValues = [copy, keeper]
        brie.attributeValues = [copy]
        #expect(try outline(.kind(milk)) == ["Cow: Brie, Comté"])

        try book.delete(keeper)
        #expect(try outline(.kind(milk)) == ["(none): Brie, Comté"])
    }

    @Test func onlyPagesOfTheBookAreListed() throws {
        book.addCheese(named: "Standing")
        try book.delete(book.addCheese(named: "Deleted"))
        let setAside = book.addCheese(named: "Set aside")
        testBook.insert(Removal(target: setAside.removalTarget, action: .unknown("archive")))
        #expect(try outline(.alphabetical) == ["S: Standing"])
    }

    // MARK: By rating

    /// The averages at each end of every heading: 4 and 4½ are under one, and 5 is alone.
    @Test func byRatingEachWholeStarTakesTheHalfStarAboveIt() throws {
        let ratings: [(name: String, stars: [StarRating])] = [
            ("1", [.one]), ("1.5", [.one, .two]), ("2", [.two]), ("2.5", [.two, .three]),
            ("3", [.three]), ("3.5", [.three, .four]), ("4", [.four]), ("4.5", [.four, .five]),
            ("5", [.five]), ("4.75, which shows as 5", [.five, .five, .five, .four]),
        ]
        for (name, stars) in ratings {
            let cheese = book.addCheese(named: name)
            for rating in stars { try testBook.addTasting(to: cheese, rated: rating) }
        }
        #expect(try outline(.rating) == [
            "5*: 4.75, which shows as 5, 5", "4*: 4.5, 4", "3*: 3.5, 3", "2*: 2.5, 2",
            "1*: 1.5, 1",
        ])
    }

    /// Names run against every other order here, so that page order can decide only the last.
    @Test func equalRatingsGoByTheLatestTastingAndThenByPage() throws {
        let (early, late) = (try day("2026-10-03"), try day("2026-11-20"))
        let older = book.addCheese(named: "A")
        try testBook.addTasting(to: older, rated: .four, on: early)
        for name in ["D", "C"] {
            try testBook.addTasting(to: book.addCheese(named: name), rated: .four, on: late)
        }
        // A tasting without a rating counts as the latest, and leaves the average alone.
        let revisited = book.addCheese(named: "E")
        try testBook.addTasting(to: revisited, rated: .four, on: early)
        try testBook.addTasting(to: revisited, on: late.advanced(by: 1))
        try testBook.addTasting(to: book.addCheese(named: "F"), rated: .five, on: early)
        let better = book.addCheese(named: "G")
        for rating in [StarRating.four, .five] {
            try testBook.addTasting(to: better, rated: rating, on: early)
        }
        #expect(try outline(.rating) == ["5*: F", "4*: G, E, C, D, A"])
    }

    @Test func theCheesesTastedAndNotRatedAndThoseNotTastedComeLast() throws {
        let (early, late) = (try day("2026-10-03"), try day("2026-11-20"))
        for name in ["Untasted", "Another"] { book.addCheese(named: name) }
        _ = try testBook.addBatch(to: book.addCheese(named: "Made"))
        try testBook.addTasting(to: book.addCheese(named: "Before"), on: early)
        try testBook.addTasting(to: book.addCheese(named: "Since"), on: late)
        #expect(try outline(.rating) == [
            "(unrated): Since, Before", "(none): Another, Made, Untasted",
        ])

        try testBook.addTasting(to: book.addCheese(named: "Rated"), rated: .one, on: early)
        #expect(try outline(.rating) == [
            "1*: Rated", "(unrated): Since, Before", "(none): Another, Made, Untasted",
        ])
        #expect(try outline(.rating, showing: .tasted) == [
            "1*: Rated", "(unrated): Since, Before",
        ])
        #expect(try outline(.rating, showing: .made) == ["(none): Made"])
    }

    /// One rule for the two: a cheese has the same stars on its page and in Contents.
    @Test func aRowHasTheRatingOfItsPageAndTheDayOfItsLatestTasting() throws {
        let latest = try day("2026-11-20")
        let cheese = book.addCheese(named: "Comté")
        try testBook.addTasting(to: cheese, rated: .three, on: day("2026-10-03"))
        try testBook.addTasting(to: cheese, on: latest)
        try testBook.addTasting(to: cheese, rated: .four, on: day("2026-10-09"))
        try book.delete(testBook.addTasting(to: cheese, rated: .one))
        book.addCheese(named: "Feta")
        let snapshot = try book.snapshot()
        let rows = try snapshot.contents(groupedBy: .alphabetical).flatMap(\.rows)
        #expect(rows.map(\.averageRating?.stars) == [3.5, nil])
        #expect(rows.map(\.averageRating) == rows.map { snapshot.averageRating(of: $0.cheese) })
        #expect(rows.map(\.lastTasted) == [latest, nil])
    }

    // MARK: Marks and the Show filter

    private func fillLogs() throws -> (tasted: Cheese, made: Cheese, both: Cheese, neither: Cheese) {
        let tasted = book.addCheese(named: "Tasted")
        _ = try testBook.addTasting(to: tasted)
        _ = try testBook.addTasting(to: tasted)
        let made = book.addCheese(named: "Made")
        _ = try testBook.addJournalEntry(to: try testBook.addBatch(to: made))
        let both = book.addCheese(named: "Both")
        _ = try testBook.addTasting(to: both)
        for _ in 0..<3 { _ = try testBook.addBatch(to: both) }
        let neither = book.addCheese(named: "Neither")
        return (tasted, made, both, neither)
    }

    @Test func aRowCarriesItsMarksAndItsCounts() throws {
        _ = try fillLogs()
        let rows = try book.snapshot().contents(groupedBy: .alphabetical).flatMap(\.rows)
        #expect(rows.map { "\($0.cheese.name) \($0.tastingCount) \($0.batchCount) \($0.isTasted) \($0.isMade)" } == [
            "Both 1 3 true true", "Made 0 1 false true", "Neither 0 0 false false",
            "Tasted 2 0 true false",
        ])
    }

    @Test func showKeepsTheCheesesTastedMadeOrNeitherAndDropsEmptyHeadings() throws {
        let cheeses = try fillLogs()
        for cheese in [cheeses.tasted, cheeses.both] {
            _ = try testBook.addValue(kindKey: "milk", named: "Cow", tickedOn: cheese)
        }
        _ = try testBook.addValue(kindKey: "milk", named: "Goat", tickedOn: cheeses.made)
        let milk = ContentsGrouping.kind(try testBook.kind("milk"))

        #expect(try outline(milk, showing: .all) == ["Cow: Both, Tasted", "Goat: Made", "(none): Neither"])
        #expect(try outline(milk, showing: .tasted) == ["Cow: Both, Tasted"])
        #expect(try outline(milk, showing: .made) == ["Cow: Both", "Goat: Made"])
        #expect(try outline(milk, showing: .notYetTried) == ["(none): Neither"])
        #expect(try outline(.alphabetical, showing: .tasted) == ["B: Both", "T: Tasted"])
        #expect(ContentsFilter.allCases == [.all, .tasted, .made, .notYetTried])
    }

    @Test func aLogThatHasNotArrivedMakesNoMark() throws {
        let cheese = book.addCheese(named: "Comté")
        testBook.insert(Tasting(day: .today,recordIdentifier: UnsetValue.identifier)).cheese = cheese
        let rows = try book.snapshot().contents(groupedBy: .alphabetical).flatMap(\.rows)
        #expect(rows.map(\.isTasted) == [false])
    }

    /// For the region under the name in each row.
    @Test func aRowGivesTheCheesesValuesOfAKindInNameOrder() throws {
        let cheese = book.addCheese(named: "Comté")
        for region in ["Jura", "Franche-Comté", "Doubs"] {
            _ = try testBook.addValue(kindKey: "region", named: region, tickedOn: cheese)
        }
        _ = try testBook.addValue(kindKey: "milk", named: "Cow", tickedOn: cheese)
        let row = try #require(try book.snapshot().contents(groupedBy: .alphabetical).first?.rows.first)
        #expect(row.values(ofKind: try testBook.kind("region")).map(\.name) == ["Doubs", "Franche-Comté", "Jura"])
        #expect(row.values(ofKind: try testBook.kind("tag")) == [])
    }
}
