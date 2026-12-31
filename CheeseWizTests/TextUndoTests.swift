import CheeseWizCore
import Testing

@testable import CheeseWiz

/// What Undo beside a field puts back, and until when.
@MainActor
struct TextUndoTests {
    // MARK: One field

    @Test func nothingIsOfferedUntilTheTextIsAnother() {
        var undo = TextUndo()
        #expect(undo.offer(at: "Soft") == nil)
        undo.begin(at: "Soft")
        #expect(undo.offer(at: "Soft") == nil)
        #expect(undo.offer(at: "Softer") == .init(text: "Soft", isRedo: false))
        // Typed back to what it was.
        #expect(undo.offer(at: "Soft") == nil)
        undo.finish(at: "Soft")
        #expect(undo.offer(at: "Soft") == nil)
    }

    @Test func undoBecomesRedoAndBackWhileTheFieldIsOpenAndAfter() {
        var undo = TextUndo()
        undo.begin(at: "Soft")
        for _ in 1...2 {
            #expect(undo.take(at: "Hard") == "Soft")
            #expect(undo.offer(at: "Soft") == .init(text: "Hard", isRedo: true))
            #expect(undo.take(at: "Soft") == "Hard")
            #expect(undo.offer(at: "Hard") == .init(text: "Soft", isRedo: false))
        }
        undo.finish(at: "Hard")
        for _ in 1...2 {
            #expect(undo.take(at: "Hard") == "Soft")
            #expect(undo.offer(at: "Soft") == .init(text: "Hard", isRedo: true))
            #expect(undo.take(at: "Soft") == "Hard")
            #expect(undo.offer(at: "Hard") == .init(text: "Soft", isRedo: false))
        }
    }

    @Test func itGoesBackToWhereTheLastEditBegan() {
        var undo = TextUndo()
        undo.begin(at: "One")
        undo.finish(at: "Two")
        // Opened and left as it was: the step before is still there.
        undo.begin(at: "Two")
        #expect(undo.offer(at: "Two") == .init(text: "One", isRedo: false))
        undo.finish(at: "Two")
        #expect(undo.offer(at: "Two") == .init(text: "One", isRedo: false))
        undo.begin(at: "Two")
        undo.finish(at: "Three")
        #expect(undo.take(at: "Three") == "Two")
        #expect(undo.offer(at: "Two") == .init(text: "Three", isRedo: true))
    }

    @Test func typingOnAfterUndoDropsWhatWasUndone() {
        var undo = TextUndo()
        undo.begin(at: "Soft")
        #expect(undo.take(at: "Hard") == "Soft")
        undo.finish(at: "Soft, ripe")
        #expect(undo.take(at: "Soft, ripe") == "Soft")
        #expect(undo.offer(at: "Soft") == .init(text: "Soft, ripe", isRedo: true))
    }

    /// The space that a suggestion of the keyboard leaves is not saved with a name.
    @Test func aNameSavedWithoutItsLastSpaceIsStillPutBack() {
        var undo = TextUndo()
        undo.begin(at: "Goat")
        undo.finish(at: "Goat's milk ")
        #expect(undo.take(at: "Goat's milk") == "Goat")
        #expect(undo.offer(at: "Goat") == .init(text: "Goat's milk", isRedo: true))
        // With nothing but that space typed there is nothing to put back.
        undo = TextUndo()
        undo.begin(at: "Goat")
        undo.finish(at: "Goat ")
        #expect(undo.offer(at: "Goat") == nil)
        // It takes nothing from what there was before.
        undo = TextUndo()
        undo.begin(at: "Goat")
        undo.finish(at: "Sheep")
        undo.begin(at: "Sheep")
        undo.finish(at: "Sheep ")
        #expect(undo.offer(at: "Sheep") == .init(text: "Goat", isRedo: false))
    }

    /// As when the next photo is swiped in while a caption is being typed.
    @Test func aFieldThatWentAwayOpenStillHasItsUndoWhenItIsOpenedAgain() {
        var undo = TextUndo()
        undo.begin(at: "Rind")
        #expect(undo.offer(at: "Rind, washed") == .init(text: "Rind", isRedo: false))
        undo.begin(at: "Rind, washed")
        #expect(undo.offer(at: "Rind, washed") == .init(text: "Rind", isRedo: false))
    }

    @Test func aTextThatChangedInAnotherWayHasNothingToPutBack() {
        var undo = TextUndo()
        undo.begin(at: "Soft")
        undo.finish(at: "Hard")
        #expect(undo.offer(at: "From elsewhere") == nil)
        #expect(undo.take(at: "From elsewhere") == nil)
    }

    // MARK: Beside the open book

    /// Changes the text of a field as the reader does, and leaves the field.
    private func edit(_ place: TextUndos.Place, in book: OpenBook) {
        book.textUndos.begin(place, at: "old", under: book.screens.count)
        book.textUndos.finish(place, at: "new")
    }

    private func isOffered(_ place: TextUndos.Place, in book: OpenBook) -> Bool {
        book.textUndos.offer(place, at: "new") != nil
    }

    @Test func eachFieldOfEachRecordHasItsOwn() throws {
        let log = try LogFixture()
        let name = TextUndos.Place(
            record: log.cheese.recordIdentifier, field: CheesePageField.name)
        edit(name, in: log.book)
        #expect(isOffered(name, in: log.book))
        for other in [
            TextUndos.Place(
                record: log.cheese.recordIdentifier, field: CheesePageField.description),
            TextUndos.Place(record: log.recipe.recordIdentifier, field: CheesePageField.name),
        ] {
            #expect(!isOffered(other, in: log.book))
        }
    }

    @Test func aScreenTakesItsOwnAlongAndLeavesThoseOfThePage() throws {
        let log = try LogFixture()
        let name = TextUndos.Place(
            record: log.cheese.recordIdentifier, field: CheesePageField.name)
        let milk = TextUndos.Place(
            record: log.batch.recordIdentifier, field: LogField.milkSource)
        let steps = TextUndos.Place(
            record: log.recipe.recordIdentifier, field: RecipeField.steps)
        edit(name, in: log.book)
        log.book.open(.batch(log.batch))
        edit(milk, in: log.book)
        log.book.open(.recipe(log.recipe))
        edit(steps, in: log.book)
        #expect([name, milk, steps].map { isOffered($0, in: log.book) } == [true, true, true])
        log.book.goBack()
        #expect([name, milk, steps].map { isOffered($0, in: log.book) } == [true, true, false])
        // It holds no record, so the batch can go for good.
        log.book.delete(log.batch)
        #expect([name, milk, steps].map { isOffered($0, in: log.book) } == [true, false, false])
        // A field on a screen that is sliding away has nobody to tell.
        log.book.textUndos.finish(milk, at: "newer")
        #expect(log.book.textUndos.offer(milk, at: "newer") == nil)
    }

    private enum WayOff: CaseIterable {
        case arrow, contents, home, newCheese, deletion

        @MainActor
        func take(from cheese: Cheese, in book: OpenBook) {
            switch self {
            case .arrow: book.turnPage(.next)
            case .contents: book.openContents()
            case .home: book.openHome()
            case .newCheese: book.addCheese()
            case .deletion: book.delete(cheese)
            }
        }
    }

    @Test(arguments: WayOff.allCases)
    private func everyWayOffThePageForgets(_ way: WayOff) throws {
        let book = try TestOpenBook(cheeses: "Brie", "Comté").book
        let brie = try #require(book.lastPage)
        let name = TextUndos.Place(record: brie.recordIdentifier, field: CheesePageField.name)
        edit(name, in: book)
        #expect(isOffered(name, in: book))
        way.take(from: brie, in: book)
        #expect(!isOffered(name, in: book))
    }
}
