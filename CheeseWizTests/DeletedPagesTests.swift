import CheeseWizCore
import Foundation
import Testing

@testable import CheeseWiz

/// Bringing pages back from Deleted, and destroying them. A UI test shows that nothing is
/// destroyed before the reader has confirmed it.
@MainActor
struct DeletedPagesTests {
    @Test func aRestoredCheeseIsBackAtItsPageNumber() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté", "Edam")
        let book = test.book
        book.turnPage(.next)
        let comte = try #require(book.lastPage)
        book.delete(comte)
        #expect(book.reading.deletedPages.map(\.name) == ["Comté"])
        #expect(book.snapshot.pageNumber(of: comte) == nil)

        try book.restore(#require(book.reading.deletedPages.first))
        #expect(book.reading.deletedPages.isEmpty)
        #expect(book.snapshot.pageNumber(of: comte) == 2)
        #expect(book.troubles.isEmpty)
        #expect(try test.reopened().pageIdentifiers == book.pageIdentifiers)
    }

    @Test func aRecipeIsListedAfterTheCheesesAndRestored() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let book = test.book
        let recipe = try #require(book.change { try $0.addRecipe(named: "Aligot", kind: .dish) })
        book.change { try $0.delete(recipe) }
        try book.delete(#require(book.lastPage))
        #expect(book.reading.deletedPages.map(\.name) == ["Brie", "Aligot"])
        #expect(book.reading.deletedPages.map(\.isRecipe) == [false, true])

        try book.restore(#require(book.reading.deletedPages.last))
        #expect(book.snapshot.recipes == [recipe])
        #expect(book.reading.deletedPages.map(\.name) == ["Brie"])
    }

    @Test func onlyTheConfirmedPageIsDestroyed() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté", "Edam")
        for _ in 0..<2 { try test.book.delete(#require(test.book.lastPage)) }
        #expect(test.book.reading.deletedPages.map(\.name) == ["Brie", "Comté"])
        try test.book.carryOut(.page(#require(test.book.reading.deletedPages.first)))
        #expect(test.book.reading.deletedPages.map(\.name) == ["Comté"])
        #expect(try test.savedNames() == ["Comté", "Edam"])
    }

    @Test func aConfirmedRecipeIsDestroyed() throws {
        let book = try TestOpenBook(cheeses: "Brie").book
        let recipe = try #require(book.change { try $0.addRecipe(named: "Aligot", kind: .dish) })
        book.change { try $0.delete(recipe) }
        try book.carryOut(.page(#require(book.reading.deletedPages.first)))
        #expect(book.reading.deletedPages.isEmpty)
        #expect(book.snapshot.recipes.isEmpty)
        #expect(book.troubles.isEmpty)
    }

    @Test func theQuestionSaysWhatWillGo() throws {
        let book = try TestOpenBook(cheeses: "Brie", "Comté").book
        let recipe = try #require(book.change { try $0.addRecipe(named: "Aligot", kind: .dish) })
        book.change { try $0.delete(recipe) }
        try book.delete(#require(book.lastPage))
        let forAll = String(localized: PermanentDeletion.everything(book.snapshot).warning)
        #expect(
            forAll == "2 pages, with everything on them, will be deleted. This cannot be undone."
        )
        let questions = book.reading.deletedPages.map { page in
            let deletion = PermanentDeletion.page(page)
            return [deletion.question, deletion.warning].map { String(localized: $0) }
                .joined(separator: " ")
        }
        #expect(
            questions == [
                """
                Delete “Brie” permanently? Its photos, tastings and makes go with it. This \
                cannot be undone.
                """,
                "Delete “Aligot” permanently? Its photos go with it. This cannot be undone.",
            ])
    }

    /// Another device's deletion arrives while the question is on the screen.
    @Test func aPageThatCameIntoDeletedAfterTheQuestionIsKept() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté", "Edam")
        let book = test.book
        let recipe = try #require(book.change { try $0.addRecipe(named: "Aligot", kind: .dish) })
        book.change { try $0.delete(recipe) }
        try book.delete(#require(book.lastPage))
        let asked = PermanentDeletion.everything(book.snapshot)

        try book.delete(#require(book.lastPage))
        #expect(book.reading.deletedPages.map(\.name) == ["Brie", "Comté", "Aligot"])
        book.carryOut(asked)
        #expect(book.reading.deletedPages.map(\.name) == ["Comté"])
        #expect(try test.savedNames() == ["Comté", "Edam"])
        #expect(book.troubles.isEmpty)
    }
}
