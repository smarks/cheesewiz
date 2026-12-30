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

    /// For the region at the right edge of each row.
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
