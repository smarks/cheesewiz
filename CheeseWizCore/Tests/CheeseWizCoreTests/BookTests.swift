import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

/// Making records and linking them, as the app does it.
struct BookTests {
    let testBook: TestBook
    let book: Book

    init() throws {
        testBook = try TestBook()
        book = testBook.book
    }

    // MARK: Pages and logs

    @Test func everyNewRecordIsSavedWithItsLinks() throws {
        let cheese = book.addCheese(named: "Comté")
        let recipe = try book.addRecipe(named: "Fondue", kind: .dish, for: cheese)
        let alone = try book.addRecipe(named: "Whey ricotta", kind: .make)
        let tasting = try book.addTasting(to: cheese)
        let batch = try book.addBatch(to: cheese)
        let entry = try book.addJournalEntry(to: batch)
        try testBook.context.save()

        let saved = try #require(try testBook.saved(Cheese.self).first)
        #expect(saved.name == "Comté")
        #expect(saved.recipes?.map(\.recordIdentifier) == [recipe.recordIdentifier])
        #expect(saved.tastings?.map(\.recordIdentifier) == [tasting.recordIdentifier])
        #expect(saved.batches?.map(\.recordIdentifier) == [batch.recordIdentifier])
        #expect(
            saved.batches?.first?.journalEntries?.map(\.recordIdentifier)
                == [entry.recordIdentifier]
        )
        let recipes = try testBook.saved(Recipe.self)
        #expect(Set(recipes.map(\.recordIdentifier)) == [recipe.recordIdentifier, alone.recordIdentifier])
        #expect(recipes.first { $0.name == "Whey ricotta" }?.cheeses == [])
    }

    @Test func aRecipeIsLinkedToACheeseOnceAndStaysInTheBookWhenTakenOff() throws {
        let comte = book.addCheese(named: "Comté")
        let gruyere = book.addCheese(named: "Gruyère")
        let fondue = try book.addRecipe(named: "Fondue", kind: .dish, for: comte)
        try book.link(fondue, to: comte)
        try book.link(fondue, to: gruyere)
        #expect(comte.recipes?.count == 1)
        #expect(fondue.cheeses?.count == 2)

        try book.unlink(fondue, from: comte)
        try book.unlink(fondue, from: gruyere)
        try testBook.context.save()
        #expect(comte.recipes == [])
        #expect(try testBook.saved(Recipe.self).map(\.name) == ["Fondue"])
    }

    @Test func aBatchFollowsAMakeRecipeAndRefusesADish() throws {
        let cheese = book.addCheese()
        let batch = try book.addBatch(to: cheese)
        let make = try book.addRecipe(named: "Farmhouse Comté", kind: .make)
        let dish = try book.addRecipe(named: "Fondue", kind: .dish)

        try book.setRecipe(make, followedBy: batch)
        #expect(batch.recipe === make)
        #expect(throws: BookError.notAMakeRecipe) { try book.setRecipe(dish, followedBy: batch) }
        #expect(batch.recipe === make)
        try book.setRecipe(nil, followedBy: batch)
        #expect(batch.recipe == nil)
    }

    @Test func aMakeRecipeThatBatchesFollowCannotBecomeADish() throws {
        let cheese = book.addCheese()
        let make = try book.addRecipe(named: "Farmhouse Comté", kind: .make)
        let batches = try (0..<2).map { _ in try testBook.addBatch(to: cheese, following: make) }
        let made = make.modifiedDate

        #expect(throws: BookError.batchesFollowRecipe(2)) {
            try book.changeKind(of: make, to: .dish, at: moment(900))
        }
        #expect(make.kind == .make)
        #expect(make.modifiedDate == made)

        // A batch destroyed, though not yet saved, follows nothing.
        try book.delete(batches[0])
        #expect(throws: BookError.batchesFollowRecipe(1)) { try book.changeKind(of: make, to: .dish) }
        try book.setRecipe(nil, followedBy: batches[1])
        try book.changeKind(of: make, to: .dish, at: moment(900))
        #expect(make.kind == .dish)
        #expect(make.modifiedDate == moment(900))
    }

    @Test func aRecipeThatBatchesFollowCanStillBeSetToAMake() throws {
        let cheese = book.addCheese()
        let make = try book.addRecipe(named: "Farmhouse Comté", kind: .make)
        _ = try testBook.addBatch(to: cheese, following: make)
        let dish = try book.addRecipe(named: "Fondue", kind: .dish)

        try book.changeKind(of: make, to: .make)
        try book.changeKind(of: dish, to: .make, at: moment(900))

        #expect(make.kind == .make)
        #expect(dish.kind == .make)
        #expect(dish.modifiedDate == moment(900))
    }

    /// Sync can leave a dish that a batch follows: one device set the recipe to a dish
    /// while another gave it a batch. Asked to stay a dish, it is not refused.
    @Test func changingARecipeToTheKindItHasDoesNothing() throws {
        let cheese = book.addCheese()
        let followed = try book.addRecipe(named: "Farmhouse Comté", kind: .make)
        _ = try testBook.addBatch(to: cheese, following: followed)
        followed.changeKind(to: .dish, at: moment(100))
        let make = try book.addRecipe(named: "Tomme", kind: .make)
        make.rename(to: "Tomme de Savoie", at: moment(100))

        try book.changeKind(of: followed, to: .dish, at: moment(900))
        try book.changeKind(of: make, to: .make, at: moment(900))

        #expect(followed.kind == .dish)
        #expect(followed.modifiedDate == moment(100))
        #expect(make.kind == .make)
        #expect(make.modifiedDate == moment(100))
    }

    @Test func aRecipeOfAnotherBookDoesNotHaveItsKindChangedHere() throws {
        let elsewhere = try TestBook()
        let recipe = try elsewhere.book.addRecipe(named: "Fondue", kind: .dish)
        #expect(throws: BookError.notInBook(.anotherContext)) {
            try book.changeKind(of: recipe, to: .make)
        }
        #expect(recipe.kind == .dish)
    }

    // MARK: Saving

    @MainActor
    @Test func theAppsBookIsTheContainersAndSavesWhenAsked() throws {
        let container = try BookContainer.make(at: .inMemory, sync: .off)
        let appBook = Book(container: container)
        #expect(!appBook.hasUnsavedChanges)

        appBook.addCheese(named: "Comté")
        #expect(appBook.hasUnsavedChanges)
        #expect(try ModelContext(container).fetch(FetchDescriptor<Cheese>()).isEmpty)

        try appBook.save()
        #expect(!appBook.hasUnsavedChanges)
        #expect(try ModelContext(container).fetch(FetchDescriptor<Cheese>()).map(\.name) == ["Comté"])
        #expect(try Book(container: container).snapshot().cheeses.map(\.name) == ["Comté"])
    }

    /// The screens read the container's main context, so the book has to write there
    /// for them to see what it does.
    @MainActor
    @Test func theAppsBookIsTheContainersMainContext() throws {
        let container = try BookContainer.make(at: .inMemory, sync: .off)
        let book = Book(container: container)
        #expect(book.context === container.mainContext)

        book.addCheese(named: "Comté")
        #expect(try container.mainContext.fetch(FetchDescriptor<Cheese>()).map(\.name) == ["Comté"])
    }

    /// Whether SwiftData then saves by itself is its own affair; what is checked is that
    /// the book asks it not to.
    @MainActor
    @Test func theAppsBookIsNotSavedBehindItsBack() throws {
        let container = try BookContainer.make(at: .inMemory, sync: .off)
        #expect(container.mainContext.autosaveEnabled)
        _ = Book(container: container)
        #expect(!container.mainContext.autosaveEnabled)
    }

    /// The container's main context does not keep the container, and SwiftData stops
    /// the program when that context is read after its container has gone. Each of
    /// these is made where the container is let go of, and is all the caller holds.
    @MainActor
    @Test func aBookASnapshotAndASearchIndexEachKeepTheStoreTheyRead() throws {
        @MainActor func bookAlone() throws -> Book {
            let book = Book(container: try BookContainer.make(at: .inMemory, sync: .off))
            book.addCheese(named: "Comté")
            try book.save()
            return book
        }
        @MainActor func snapshotAlone() throws -> BookSnapshot { try bookAlone().snapshot() }
        @MainActor func indexAlone() throws -> SearchIndex { try SearchIndex(try snapshotAlone()) }

        // Made inside a pool of their own, so that whatever was only waiting to be
        // let go of is gone before they are read.
        let book = try autoreleasepool { try bookAlone() }
        #expect(try book.snapshot().cheeses.map(\.name) == ["Comté"])
        let snapshot = try autoreleasepool { try snapshotAlone() }
        #expect(snapshot.cheeses.map(\.name) == ["Comté"])
        #expect(snapshot.cheeses.map { snapshot.pagePhotos(of: $0).all } == [[]])
        // Held while its results are read: a record keeps no store itself.
        let index = try autoreleasepool { try indexAlone() }
        #expect(index.results(for: "comte").map(\.cheese.name) == ["Comté"])
    }

    @Test func aDefaultPhotoIsChosenFromThePagesOwnGallery() throws {
        let cheese = book.addCheese()
        let recipe = try book.addRecipe(named: "Fondue", kind: .dish, for: cheese)
        let ofCheese = try testBook.addPhoto(to: .cheese(cheese))
        let ofTasting = try testBook.addPhoto(to: .tasting(book.addTasting(to: cheese)))
        let ofRecipe = try testBook.addPhoto(to: .recipe(recipe))

        try book.setDefaultPhoto(ofTasting, of: cheese)
        #expect(try defaultPhoto(of: cheese) === ofTasting)
        #expect(throws: BookError.photoNotInGallery) { try book.setDefaultPhoto(ofRecipe, of: cheese) }
        #expect(try defaultPhoto(of: cheese) === ofTasting)
        try book.setDefaultPhoto(nil, of: cheese)
        #expect(try defaultPhoto(of: cheese) == nil)

        try book.setDefaultPhoto(ofRecipe, of: recipe)
        #expect(try defaultPhoto(of: recipe) === ofRecipe)
        #expect(throws: BookError.photoNotInGallery) { try book.setDefaultPhoto(ofCheese, of: recipe) }
        try book.setDefaultPhoto(nil, of: recipe)
        #expect(try defaultPhoto(of: recipe) == nil)
    }

    // MARK: Values and tags by name

    @Test func aTypedNameGivesTheValueAlreadyInTheBookWithItsSpelling() throws {
        let tag = try testBook.kind("tag")
        let first = try book.value(ofKind: tag, named: "Holiday board")
        let again = try book.value(ofKind: tag, named: "  holiday   BÖARD ")
        #expect(again === first)
        #expect(again.name == "Holiday board")
        #expect(try book.snapshot().values(ofKind: tag).count == 1)
    }

    @Test func aNewValueKeepsWhatWasTypedWithoutTheSpacesAroundIt() throws {
        let value = try book.value(ofKind: testBook.kind("region"), named: "  Franche-Comté, France\n")
        #expect(value.name == "Franche-Comté, France")
        #expect(value.kindKey == "region")
    }

    @Test func theSameNameInAnotherKindIsAnotherValue() throws {
        let milk = try book.value(ofKind: testBook.kind("milk"), named: "Goat")
        let tag = try book.value(ofKind: testBook.kind("tag"), named: "goat")
        #expect(milk !== tag)
        #expect(tag.name == "goat")
    }

    /// Spaces, line breaks, control characters, an accent with no letter under it, the
    /// blank braille cell, the two replacement characters, a private-use character,
    /// invisible format characters and the Hangul fillers.
    @Test(arguments: [
        "", "   ", "\n\t", "\u{200B}", "\u{0000}", "\u{0007}", "\u{001F}", "\u{0085}", "\u{0301}",
        " \u{0301}\u{0308} ", "\u{2800}", "\u{FFFC}", "\u{FFFD}", "\u{E000}", "\u{200E}", "\u{115F}",
        "\u{3164}", "\u{2028}", "\u{00A0}\u{2003}", "\u{FE0F}",
    ])
    func aNameThatShowsNothingIsRefused(name: String) throws {
        let tag = try testBook.kind("tag")
        #expect(throws: BookError.emptyName) { try book.value(ofKind: tag, named: name) }
        #expect(try book.snapshot().values(ofKind: tag) == [])
    }

    @Test(arguments: ["a", "é", "5", "½", "-", "?", "+", "€", "🧀", "奶酪", "чеддер", "a\u{0301}\u{200D}b"])
    func aNameThatShowsAnythingIsKeptAsTyped(name: String) throws {
        let tag = try testBook.kind("tag")
        #expect(try book.value(ofKind: tag, named: name).name == name)
    }

    @Test func invisibleSpacesAroundANameAreDroppedWithTheOthers() throws {
        let tag = try testBook.kind("tag")
        #expect(try book.value(ofKind: tag, named: "\u{200B}Cow\u{200B} ").name == "Cow")
    }

    @Test func aLineBreakInsideANameBecomesASpace() throws {
        let tag = try testBook.kind("tag")
        #expect(try book.value(ofKind: tag, named: "Holi\nday").name == "Holi day")
        // One tag, however the break was typed: the spelling in the book is given back.
        for typed in ["Holi\r\nday", "Holi\u{2028}day", "Holi\tday", "Holi\u{0085}day", "holi day"] {
            #expect(try book.value(ofKind: tag, named: typed).name == "Holi day")
        }
        #expect(try book.snapshot().values(ofKind: tag).count == 1)
        #expect(try book.value(ofKind: testBook.kind("milk"), named: "Ewe\r\nmilk").name == "Ewe milk")
    }

    @Test func theValuesOfAKindAreOnlyItsOwnInNameOrder() throws {
        let milk = try testBook.kind("milk")
        for name in ["Sheep", "cow", "Yak", "Goat", "Buffalo", "Ädelost", "camel", "Mare"] {
            _ = try book.value(ofKind: milk, named: name)
        }
        for name in ["favorite", "Alpine"] { _ = try book.value(ofKind: testBook.kind("tag"), named: name) }
        _ = try book.value(ofKind: testBook.kind("rennet"), named: "Animal")
        let snapshot = try book.snapshot()
        #expect(snapshot.values(ofKind: milk).map(\.name) == [
            "Ädelost", "Buffalo", "camel", "cow", "Goat", "Mare", "Sheep", "Yak",
        ])
        #expect(snapshot.values(ofKind: try testBook.kind("tag")).map(\.name) == ["Alpine", "favorite"])
        #expect(snapshot.values(ofKind: try testBook.kind("texture")) == [])
    }

    @Test func theRecipesAreInNameOrder() throws {
        for name in ["Raclette", "fondue", "Tomme", "Aligot", "Élevage", "Mornay", "gougères", "Welsh rarebit"] {
            try book.addRecipe(named: name, kind: .dish)
        }
        #expect(try book.snapshot().recipes.map(\.name) == [
            "Aligot", "Élevage", "fondue", "gougères", "Mornay", "Raclette", "Tomme", "Welsh rarebit",
        ])
    }

    /// The value typed is found among the values of its own kind, whatever marks say.
    @Test func aTagMarkedAsMergedIntoAMilkStillStands() throws {
        let milk = try testBook.kind("milk")
        let tag = try testBook.kind("tag")
        let cheese = book.addCheese()
        let goat = try testBook.addValue(kindKey: "milk", named: "Goat", tickedOn: cheese)
        let label = try testBook.addValue(kindKey: "tag", named: "goat", tickedOn: cheese)
        label.mergedIntoIdentifier = goat.recordIdentifier

        let snapshot = try book.snapshot()
        #expect(snapshot.values(ofKind: tag) == [label])
        #expect(snapshot.values(ofKind: milk) == [goat])
        #expect(snapshot.values(tickedOn: cheese) == [goat, label].sorted { $0.recordIdentifier < $1.recordIdentifier })
        #expect(try book.value(ofKind: tag, named: "Goat") === label)
    }

    @Test func typingADeletedValuesNameMakesANewOneTickedOnNoCheese() throws {
        let tag = try testBook.kind("tag")
        let cheese = book.addCheese()
        let deleted = try testBook.addValue(kindKey: "tag", named: "favorite", tickedOn: cheese)
        testBook.insert(Removal(target: deleted.removalTarget, action: .remove))

        let typed = try book.value(ofKind: tag, named: "Favorite")
        #expect(typed !== deleted)
        #expect(typed.name == "Favorite")
        let snapshot = try book.snapshot()
        #expect(snapshot.values(ofKind: tag) == [typed])
        #expect(snapshot.cheeses(tickedWith: typed) == [])
        #expect(snapshot.values(tickedOn: cheese) == [])
    }

    @Test func typingTheOldNameOfAFoldedCopyMakesANewValue() throws {
        let milk = try testBook.kind("milk")
        let keeper = testBook.insert(AttributeValue(kindKey: "milk", name: "Cow's milk"))
        let copy = testBook.insert(AttributeValue(kindKey: "milk", name: "Cow"))
        copy.mergedIntoIdentifier = keeper.recordIdentifier

        let typed = try book.value(ofKind: milk, named: "cow")
        #expect(typed !== copy)
        #expect(typed !== keeper)
        #expect(try book.snapshot().values(ofKind: milk) == [typed, keeper])
    }

    @Test func ofTwoStandingValuesWithOneNameTheOneCreatedFirstIsGiven() throws {
        let earlier = Date(timeIntervalSinceReferenceDate: 1_000)
        let later = Date(timeIntervalSinceReferenceDate: 2_000)
        testBook.insert(AttributeValue(kindKey: "milk", name: "COW", createdDate: later))
        let first = testBook.insert(AttributeValue(kindKey: "milk", name: "Cow", createdDate: earlier))
        testBook.insert(AttributeValue(kindKey: "milk", name: "cow", createdDate: later))
        #expect(try book.value(ofKind: testBook.kind("milk"), named: "cow") === first)
    }

    @Test(arguments: ["\u{2028}", "\u{2029}"])
    func aLineOrParagraphSeparatorInANewNameBecomesASpace(separator: String) throws {
        let tag = try testBook.kind("tag")
        #expect(try book.value(ofKind: tag, named: "Holi\(separator)day").name == "Holi day")
    }

    /// A default the gallery would not show would be a picture the reader never sees.
    @Test func aPhotoTheGalleryDoesNotShowCannotBeMadeTheDefault() throws {
        let comte = try testBook.starterCheese()
        let removed = try testBook.starterPhoto("photo.comte-1", on: comte)
        testBook.insert(Removal(target: removed.removalTarget, action: .remove))
        let aside = try testBook.starterPhoto("photo.comte-2", on: comte)
        testBook.setAside(aside.removalTarget)
        let recipe = try book.addRecipe(named: "Fondue", kind: .dish)
        let ofRecipe = try testBook.addPhoto(to: .recipe(recipe))
        testBook.setAside(ofRecipe.removalTarget)
        let elsewhere = try TestBook()
        let foreign = try elsewhere.addPhoto(to: .cheese(elsewhere.addCheese()))

        #expect(throws: BookError.photoNotInGallery) { try book.setDefaultPhoto(removed, of: comte) }
        #expect(throws: BookError.photoNotInGallery) { try book.setDefaultPhoto(aside, of: comte) }
        #expect(throws: BookError.photoNotInGallery) { try book.setDefaultPhoto(ofRecipe, of: recipe) }
        #expect(throws: BookError.notInBook(.anotherContext)) { try book.setDefaultPhoto(foreign, of: comte) }
        #expect(comte.defaultPhotoIdentifier == nil)
        #expect(recipe.defaultPhotoIdentifier == nil)
    }
}
