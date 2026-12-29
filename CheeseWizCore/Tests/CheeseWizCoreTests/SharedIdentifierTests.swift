import Foundation
import Testing

@testable import CheeseWizCore

/// Two records never share an identifier. If a damaged store held two, the one created
/// first is read and the other is treated as not arrived, and a change made through
/// `Book`, which reads only the records that bear on it, has to judge them as the
/// snapshot does, which reads them all.
struct SharedIdentifierTests {
    let testBook: TestBook
    let book: Book

    init() throws {
        testBook = try TestBook()
        book = testBook.book
    }

    @Test func ofTwoCheesesWithOneIdentifierOnlyTheFirstCreatedIsAPageForBookToo() throws {
        let identifier = UUID()
        let second = testBook.insert(Cheese(name: "Second", recordIdentifier: identifier, createdDate: moment(2)))
        let first = testBook.insert(Cheese(name: "First", recordIdentifier: identifier, createdDate: moment(1)))
        #expect(try book.snapshot().cheeses == [first])
        #expect(throws: BookError.notInBook(.notArrived)) { try book.addTasting(to: second) }
        #expect(throws: BookError.notInBook(.notArrived)) { try book.delete(second) }

        // One removal names them both, and Deleted lists the one that is read.
        try book.delete(first, at: moment(10))
        #expect(try book.snapshot().deletedCheeses == [first])
        #expect(throws: BookError.notInDeleted) { try book.deletePermanently(second) }
        #expect(throws: BookError.notInDeleted) { try book.restore(second) }
        try book.deletePermanently(first)
        try testBook.context.save()
        #expect(try testBook.saved(Cheese.self).map(\.name) == ["Second"])
    }

    /// The keeper a starter copy is marked into is hidden by an older cheese with its
    /// identifier, so the mark leads nowhere and the copy stands.
    @Test func aStarterCopyWhoseKeeperSharesAnIdentifierWithAnOlderCheeseStandsForBookToo() throws {
        let shared = UUID()
        let older = testBook.insert(Cheese(name: "Older", recordIdentifier: shared, createdDate: moment(1)))
        let key = try StarterKey("cheese.comte")
        let keeper = testBook.insert(
            try Cheese(starterKey: key, name: "Comté", recordIdentifier: shared, createdDate: moment(2))
        )
        let copy = testBook.insert(try Cheese(starterKey: key, name: "Comté", createdDate: moment(3)))
        copy.mergedIntoIdentifier = shared

        #expect(try book.snapshot().cheeses == [copy, older])
        _ = try book.addTasting(to: copy)
        #expect(throws: BookError.notInBook(.notArrived)) { try book.addTasting(to: keeper) }
        try book.delete(copy)
        #expect(try book.snapshot().deletedCheeses == [copy])
        try book.deletePermanently(copy)
        try testBook.context.save()
        #expect(try testBook.saved(Cheese.self).map(\.name).sorted() == ["Comté", "Older"])
    }

    /// Values are worked out within their kind, so a milk and a tag with one identifier
    /// are both read, by the snapshot and by `Book` alike.
    @Test func aMilkAndATagWithOneIdentifierBothStand() throws {
        let identifier = UUID()
        let milk = testBook.insert(
            AttributeValue(kindKey: "milk", name: "Cow", recordIdentifier: identifier, createdDate: moment(1))
        )
        let tag = testBook.insert(
            AttributeValue(kindKey: "tag", name: "holiday", recordIdentifier: identifier, createdDate: moment(2))
        )
        let cheese = book.addCheese()
        try book.tick(tag, on: cheese)
        try book.tick(milk, on: cheese)

        let snapshot = try book.snapshot()
        #expect(snapshot.values(tickedOn: cheese) == [milk, tag])
        #expect(snapshot.values(ofKind: try testBook.kind("tag")) == [tag])
        #expect(snapshot.values(ofKind: try testBook.kind("milk")) == [milk])
        #expect(snapshot.cheeses(tickedWith: tag) == [cheese])
        #expect(try book.value(ofKind: testBook.kind("tag"), named: "Holiday") === tag)
        #expect(try book.value(ofKind: testBook.kind("milk"), named: "cow") === milk)
    }

    @Test func ofTwoValuesOfOneKindWithOneIdentifierOnlyTheFirstCreatedIsReadForBookToo() throws {
        let identifier = UUID()
        let second = testBook.insert(
            AttributeValue(kindKey: "milk", name: "Goat", recordIdentifier: identifier, createdDate: moment(2))
        )
        let first = testBook.insert(
            AttributeValue(kindKey: "milk", name: "Cow", recordIdentifier: identifier, createdDate: moment(1))
        )
        let cheese = book.addCheese()
        #expect(try book.snapshot().values(ofKind: try testBook.kind("milk")) == [first])
        #expect(throws: BookError.notInBook(.notArrived)) { try book.tick(second, on: cheese) }
        // The name of the one that is not read is free.
        #expect(try book.value(ofKind: testBook.kind("milk"), named: "Goat") !== second)
    }
}
