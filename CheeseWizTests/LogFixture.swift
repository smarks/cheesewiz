import CheeseWizCore
import Foundation
import Testing

@testable import CheeseWiz

/// A book of one cheese with something in both its logs.
@MainActor
struct LogFixture {
    let test: TestOpenBook
    let cheese: Cheese
    let tasting: Tasting
    let batch: Batch
    let note: JournalEntry
    let recipe: Recipe

    var book: OpenBook { test.book }

    init() throws {
        test = try TestOpenBook(cheeses: "Tomme de Savoie")
        let cheese = try #require(test.book.lastPage)
        self.cheese = cheese
        let records = test.records

        let earlier = try records.addTasting(to: cheese, on: Self.daysAgo(118))
        earlier.rating = .three
        earlier.whereBought = "Supermarket"
        earlier.notes = "Pre-cut wedge, dry at the edges."
        tasting = try records.addTasting(to: cheese, on: Self.daysAgo(15))
        tasting.rating = .five
        tasting.whereBought = "Saturday market"
        tasting.notes = """
            Brown butter and toasted hazelnut, with a rind that smells of the cellar. Better \
            after an hour on the board than straight from the paper.
            """

        recipe = try records.addRecipe(named: "Alpine tomme", kind: .make, for: cheese)
        batch = try records.addBatch(to: cheese, madeOn: Self.daysAgo(87))
        try records.setRecipe(recipe, followedBy: batch)
        batch.milkSource = "Raw cow, local dairy"
        batch.dayOpened = Self.daysAgo(9)
        batch.verdictRating = .four
        batch.verdictNotes = "Supple, a little sharp near the rind."
        note = try records.addJournalEntry(to: batch, on: Self.daysAgo(87))
        note.text = "Pressed overnight at 20 lb."
        try records.addJournalEntry(to: batch, on: Self.daysAgo(85)).text =
            "Out of the brine, into the cave."
        try records.addBatch(to: cheese, madeOn: Self.daysAgo(200))
        try records.save()
        // Reads the book again, with all of this in it.
        book.change { _ in }
    }

    static func daysAgo(_ count: Int) -> Day { .today.advanced(by: -count) }
}
