import CheeseWizCore
import Testing

@testable import CheeseWiz

@MainActor
struct LogSummaryTests {
    @Test func aTastingThatWasNotRatedCountsButHasNoSayInTheAverage() throws {
        let test = try TestOpenBook(cheeses: "Comté")
        let cheese = try #require(test.book.lastPage)
        try test.records.addTasting(to: cheese).rating = .three
        try test.records.addTasting(to: cheese)
        try test.records.addBatch(to: cheese)
        let summary = LogSummary(of: cheese, in: test.book.snapshot)
        #expect(summary.averageRating?.stars == 3)
        #expect(summary.tastingCount == 2)
        #expect(summary.batchCount == 1)
        #expect(!summary.isEmpty)
    }

    @Test func aMakeWithoutATastingIsStillSomethingToShow() throws {
        let test = try TestOpenBook(cheeses: "Comté")
        let cheese = try #require(test.book.lastPage)
        #expect(LogSummary(of: cheese, in: test.book.snapshot).isEmpty)
        try test.records.addBatch(to: cheese)
        #expect(!LogSummary(of: cheese, in: test.book.snapshot).isEmpty)
    }
}
