import CheeseWizCore
import Testing

@testable import CheeseWiz

/// What a pause in the typing does to the book. `MacLogWindowTests` has the pause itself.
@MainActor
struct TypingPauseTests {
    @Test func aNameSavedAtAPauseTakesItsPlaceInTheOrderWhenItsFieldIsLeft() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté", "Edam")
        let brie = try #require(test.book.lastPage)
        test.book.rename(brie, to: "Feta")
        test.book.saveAtPause()
        #expect(try test.savedNames() == ["Comté", "Edam", "Feta"])
        #expect(!test.book.hasUnsavedEdits)
        #expect(test.book.snapshot.pageNumber(of: brie) == 1)

        // Nothing is unsaved, and there is still something to read.
        test.book.saveEdits()
        #expect(test.book.snapshot.pageNumber(of: brie) == 3)
    }

    @Test func aPauseThatCannotSaveSaysSoUntilASaveWorks() throws {
        let test = try TestOpenBook(cheeses: "Brie")
        try test.book.rename(#require(test.book.lastPage), to: "Feta")
        test.disk.isFull = true
        test.book.saveAtPause()
        #expect(test.book.troubles.map(\.kind) == [.saving])
        #expect(test.book.hasUnsavedEdits)

        test.disk.isFull = false
        test.book.saveAtPause()
        #expect(test.book.troubles.isEmpty)
        #expect(try test.savedNames() == ["Feta"])
    }
}
