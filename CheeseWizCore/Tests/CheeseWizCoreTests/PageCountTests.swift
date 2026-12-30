import Testing

@testable import CheeseWizCore

/// How many cheeses use a value, which Settings → Lists shows and its questions state.
struct PageCountTests {
    private let testBook: TestBook
    private let milk: AttributeKind

    init() throws {
        testBook = try TestBook()
        milk = try testBook.kind("milk")
    }

    @Test func eachValueIsCountedOnThePagesThatShowIt() throws {
        let brie = testBook.addCheese(named: "Brie")
        let manchego = testBook.addCheese(named: "Manchego")
        let feta = testBook.addCheese(named: "Feta")
        let cow = try testBook.addValue(kindKey: "milk", named: "Cow", tickedOn: brie)
        let sheep = try testBook.addValue(kindKey: "milk", named: "Sheep", tickedOn: manchego)
        try testBook.book.tick(sheep, on: feta)
        let unused = try testBook.book.value(ofKind: milk, named: "Yak")
        _ = try testBook.addValue(kindKey: "tag", named: "summer", tickedOn: feta)

        var snapshot = try testBook.book.snapshot()
        #expect(snapshot.pageCounts(ofKind: milk) == [cow: 1, sheep: 2])
        #expect(snapshot.pageCount(showingAnyOf: [unused]) == 0)

        // A page in Deleted does not show the value, and comes back with it.
        try testBook.book.delete(feta)
        snapshot = try testBook.book.snapshot()
        #expect(snapshot.pageCounts(ofKind: milk) == [cow: 1, sheep: 1])
    }

    /// What the question of a merge says, against what the merge then does.
    @Test func aPageThatShowsBothOfTwoValuesIsCountedOnceForTheirMerge() throws {
        let both = testBook.addCheese(named: "Feta")
        let one = testBook.addCheese(named: "Manchego")
        let sheep = try testBook.addValue(kindKey: "milk", named: "Sheep", tickedOn: both)
        let ewe = try testBook.addValue(kindKey: "milk", named: "Ewe", tickedOn: both)
        try testBook.book.tick(ewe, on: one)

        let promised = try testBook.book.snapshot().pageCount(showingAnyOf: [sheep, ewe])
        #expect(promised == 2)
        try testBook.book.merge(ewe, into: sheep)
        #expect(try testBook.book.snapshot().pageCounts(ofKind: milk) == [sheep: promised])
    }
}
