import SwiftData
import Testing

@testable import CheeseWizCore

struct FollowingTests {
    private let testBook: TestBook
    private var book: Book { testBook.book }

    init() throws {
        testBook = try TestBook()
    }

    @Test func onlyMakeRecipesInTheBookAreOffered() throws {
        let cheese = book.addCheese()
        try book.addRecipe(named: "Washed rind", kind: .make, for: cheese)
        try book.addRecipe(named: "Alpine tomme", kind: .make)
        try book.addRecipe(named: "Fondue", kind: .dish, for: cheese)
        let deleted = try book.addRecipe(named: "Blue", kind: .make, for: cheese)
        try book.delete(deleted, at: moment(100))
        #expect(try book.snapshot().makeRecipes.map(\.name) == ["Alpine tomme", "Washed rind"])
    }

    @Test func aBatchSaysThatTheRecipeItFollowedIsInDeleted() throws {
        let cheese = book.addCheese()
        let recipe = try book.addRecipe(named: "Tomme", kind: .make)
        let batch = try testBook.addBatch(to: cheese, following: recipe)
        let plain = try testBook.addBatch(to: cheese)
        try book.addRecipe(named: "Another", kind: .make)
        #expect(try book.snapshot().deletedRecipe(followedBy: batch) == nil)

        try book.delete(recipe, at: moment(100))
        #expect(try book.snapshot().deletedRecipe(followedBy: batch) === recipe)
        #expect(try book.snapshot().deletedRecipe(followedBy: plain) == nil)

        try book.restore(recipe, at: moment(200))
        #expect(try book.snapshot().deletedRecipe(followedBy: batch) == nil)
        #expect(try book.snapshot().recipe(followedBy: batch) === recipe)
    }

    @Test func aBatchWhoseRecipeIsGoneForGoodFollowedNone() throws {
        let cheese = book.addCheese()
        let recipe = try book.addRecipe(named: "Tomme", kind: .make)
        let batch = try testBook.addBatch(to: cheese, following: recipe)
        try book.save()
        try book.delete(recipe, at: moment(100))
        try book.deletePermanently(recipe)
        try book.save()
        #expect(try book.snapshot().deletedRecipe(followedBy: batch) == nil)
        #expect(try book.snapshot().recipe(followedBy: batch) == nil)
        #expect(batch.recipe == nil)
    }
}
