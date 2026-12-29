import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

/// What this version of the app makes of a value that only a later version would write.
/// A stored value is permanent once it has synced, so each one that names a choice is kept
/// as text or a number, and reading one that is not understood must do no harm.
struct LaterVersionTests {
    private func withBook(
        holding rows: [StoreRow],
        _ body: (ModelContext) throws -> Void
    ) throws {
        try withTemporaryFolder { folder in
            let address = folder.appending(path: "Book.store")
            try writeStore(at: address, holding: rows)
            let container = try BookContainer.make(at: .onDisk(address), sync: .off)
            try body(ModelContext(container))
        }
    }

    /// The words are synced, so they are fixed for good.
    @Test func theStoredWordsAreTheOnesRecorded() {
        #expect(RemovalAction.remove.storedKey == "remove")
        #expect(RemovalAction.restore.storedKey == "restore")
        #expect(RemovalAction(storedKey: "remove") == .remove)
        #expect(RemovalAction(storedKey: "restore") == .restore)
        #expect(RecipeKind.dish.rawValue == "dish")
        #expect(RecipeKind.make.rawValue == "make")
    }

    @Test func anActionNotKnownHereIsKeptApartFromARemovalAndKeepsItsWord() throws {
        try withBook(holding: [StoreRow(Removal.self, ["actionKey": "archive"])]) { context in
            let removals = try context.fetch(FetchDescriptor<Removal>())
            #expect(removals.map(\.actionKey) == ["archive"])
            #expect(removals.map(\.action) == [.unknown("archive")])
            #expect(removals.map(\.action.storedKey) == ["archive"])
        }
    }

    @Test func theTwoActionsKnownHereAreReadAsWritten() throws {
        for action in [RemovalAction.remove, .restore] {
            let row = StoreRow(Removal.self, ["actionKey": action.storedKey])
            try withBook(holding: [row]) { context in
                let removals = try context.fetch(FetchDescriptor<Removal>())
                #expect(removals.map(\.action) == [action])
            }
        }
    }

    /// Read from a store, through the ledger, as the app reads it.
    @Test func aTargetWhoseLatestActionIsNotKnownHereIsSetAside() throws {
        let target = RemovalTarget.record(UUID())
        func row(_ action: String, at seconds: TimeInterval) -> StoreRow {
            StoreRow(
                Removal.self,
                [
                    "actionKey": action, "target": target.storedForm,
                    "recordIdentifier": UUID(),
                    "createdDate": Date(timeIntervalSinceReferenceDate: seconds),
                ]
            )
        }
        try withBook(holding: [row("remove", at: 100), row("archive", at: 200)]) { context in
            let ledger = try RemovalLedger(in: context)
            #expect(ledger.disposition(of: target) == .setAside)
        }
        try withBook(holding: [row("archive", at: 200), row("restore", at: 300)]) { context in
            let ledger = try RemovalLedger(in: context)
            #expect(ledger.disposition(of: target) == .inBook)
        }
    }

    @Test func aRecipeOfAKindNotKnownHereHasNoKindAndOneChangedToADishIsNotFollowed() throws {
        try withBook(holding: [StoreRow(Recipe.self, ["kindKey": "drink"])]) { context in
            let recipes = try context.fetch(FetchDescriptor<Recipe>())
            #expect(recipes.map(\.kindKey) == ["drink"])
            #expect(recipes.map(\.kind) == [nil])

            // The row was written without an identifier of its own, so it reads as not
            // arrived; the rule about kinds is asked of a recipe that is in the book.
            let book = Book(context: context)
            let known = try book.addRecipe(named: "Tomme", kind: .make)
            known.changeKind(to: .dish)
            let batch = try book.addBatch(to: book.addCheese())
            #expect(throws: BookError.notAMakeRecipe) { try book.setRecipe(known, followedBy: batch) }
        }
    }

    @Test func aBatchMayFollowARecipeOfAKindNotKnownHere() throws {
        let row = StoreRow(
            Recipe.self,
            ["kindKey": "drink", "recordIdentifier": UUID(), "createdDate": Date.now]
        )
        try withBook(holding: [row]) { context in
            let recipe = try #require(try context.fetch(FetchDescriptor<Recipe>()).first)
            let book = Book(context: context)
            let batch = try book.addBatch(to: book.addCheese())
            try book.setRecipe(recipe, followedBy: batch)
            #expect(batch.recipe === recipe)
        }
    }

    @Test func aRatingOutsideOneToFiveReadsAsNotRated() throws {
        try withBook(holding: [StoreRow(Tasting.self, ["ratingStars": 9])]) { context in
            let tastings = try context.fetch(FetchDescriptor<Tasting>())
            #expect(tastings.count == 1)
            #expect(tastings.map(\.rating) == [nil])
        }
    }
}
