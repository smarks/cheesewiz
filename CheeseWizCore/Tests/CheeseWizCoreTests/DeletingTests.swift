import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

struct DeletingTests {
    let testBook: TestBook
    let book: Book

    init() throws {
        testBook = try TestBook()
        book = testBook.book
    }

    /// How many records of each model the store holds, once saved.
    private func saved() throws -> [String: Int] {
        try testBook.context.save()
        return [
            "cheeses": try testBook.saved(Cheese.self).count,
            "values": try testBook.saved(AttributeValue.self).count,
            "photos": try testBook.saved(Photo.self).count,
            "originals": try testBook.saved(PhotoOriginal.self).count,
            "recipes": try testBook.saved(Recipe.self).count,
            "tastings": try testBook.saved(Tasting.self).count,
            "batches": try testBook.saved(Batch.self).count,
            "entries": try testBook.saved(JournalEntry.self).count,
            "removals": try testBook.saved(Removal.self).count,
        ]
    }

    /// A cheese with one of everything a page can hold: a photo of its own, a tasting
    /// with a photo, a batch following a recipe with a journal entry and its photo, a
    /// second recipe, a milk and a tag.
    private func fill(_ cheese: Cheese) throws {
        _ = try testBook.addPhoto(to: .cheese(cheese))
        _ = try testBook.addPhoto(to: .tasting(try testBook.addTasting(to: cheese)))
        let make = try testBook.addRecipe(named: "Tomme", kind: .make, for: cheese)
        let entry = try testBook.addJournalEntry(to: try testBook.addBatch(to: cheese, following: make))
        _ = try testBook.addPhoto(to: .journalEntry(entry))
        _ = try testBook.addRecipe(named: "Fondue", kind: .dish, for: cheese)
        _ = try testBook.addValue(kindKey: "milk", named: "Cow", tickedOn: cheese)
        _ = try testBook.addValue(kindKey: "tag", named: "favorite", tickedOn: cheese)
    }

    // MARK: Deleted and restore

    @Test func aDeletedCheeseMovesToDeletedUnchangedAndItsRecipesStay() throws {
        let comte = book.addCheese(named: "Comté")
        let brie = book.addCheese(named: "Brie")
        try fill(comte)
        let modified = comte.modifiedDate
        let before = try saved()

        try book.delete(comte)
        let snapshot = try book.snapshot()
        #expect(snapshot.cheeses == [brie])
        #expect(snapshot.deletedCheeses == [comte])
        #expect(snapshot.deletedCount == 1)
        #expect(snapshot.recipes.map(\.name) == ["Fondue", "Tomme"])
        #expect(comte.name == "Comté")
        #expect(comte.modifiedDate == modified)
        #expect(comte.tastings?.count == 1)
        #expect(try testBook.removals() == ["remove record:\(comte.recordIdentifier.uuidString)"])
        var after = before
        after["removals"] = 1
        #expect(try saved() == after)
    }

    @Test func restoringPutsThePageBackAsItWas() throws {
        let comte = book.addCheese(named: "Comté")
        try fill(comte)
        try book.delete(comte, at: moment(100))
        try book.restore(comte, at: moment(200))

        let snapshot = try book.snapshot()
        #expect(snapshot.cheeses == [comte])
        #expect(snapshot.deletedCheeses == [])
        #expect(snapshot.deletedCount == 0)
        #expect(snapshot.values(tickedOn: comte).map(\.name) == ["Cow", "favorite"])
        #expect(comte.tastings?.count == 1)
        #expect(comte.recipes?.count == 2)
    }

    @Test func deletedListsCheesesAndRecipesByNameAndCountsBoth() throws {
        for name in ["Zamorano", "brie", "Ädelost", "Comté"] { try book.delete(book.addCheese(named: name)) }
        for name in ["Raclette", "fondue", "Aligot"] {
            try book.delete(try book.addRecipe(named: name, kind: .dish))
        }
        book.addCheese(named: "Standing")
        let snapshot = try book.snapshot()
        #expect(snapshot.deletedCheeses.map(\.name) == ["Ädelost", "brie", "Comté", "Zamorano"])
        #expect(snapshot.deletedRecipes.map(\.name) == ["Aligot", "fondue", "Raclette"])
        #expect(snapshot.deletedCount == 7)
        #expect(snapshot.cheeses.map(\.name) == ["Standing"])
        #expect(snapshot.recipes == [])
    }

    @Test func aRecipeIsDeletedAndRestoredTheSameWay() throws {
        let cheese = book.addCheese()
        let tomme = try testBook.addRecipe(named: "Tomme", kind: .make, for: cheese)
        try book.delete(tomme, at: moment(100))
        #expect(try book.snapshot().recipes == [])
        #expect(try book.snapshot().deletedRecipes == [tomme])
        // The page is not changed, so its links are there when it comes back.
        #expect(tomme.cheeses ?? [] == [cheese])

        try book.restore(tomme, at: moment(200))
        #expect(try book.snapshot().recipes == [tomme])
        #expect(try book.snapshot().deletedRecipes == [])
    }

    @Test func aStarterCheeseIsDeletedByItsKeySoThatALaterCopyIsDeletedToo() throws {
        let comte = try testBook.starterCheese("cheese.comte", named: "Comté")
        try book.delete(comte)
        #expect(try testBook.removals() == ["remove starter:cheese.comte"])

        let late = try testBook.starterCheese("cheese.comte", named: "Comté", created: 50)
        late.mergedIntoIdentifier = comte.recordIdentifier
        let snapshot = try book.snapshot()
        #expect(snapshot.cheeses == [])
        // Folded into the first, it is part of that entry.
        #expect(snapshot.deletedCheeses == [comte])
    }

    @Test func onlyAStandingPageCanBeDeletedAndOnlyOneInDeletedRestored() throws {
        let cheese = book.addCheese()
        let recipe = try book.addRecipe(kind: .dish)
        #expect(throws: BookError.notInDeleted) { try book.restore(cheese) }
        #expect(throws: BookError.notInDeleted) { try book.restore(recipe) }
        #expect(throws: BookError.notInDeleted) { try book.deletePermanently(cheese) }
        #expect(throws: BookError.notInDeleted) { try book.deletePermanently(recipe) }

        try book.delete(cheese)
        try book.delete(recipe)
        #expect(throws: BookError.notInBook(.removed)) { try book.delete(cheese) }
        #expect(throws: BookError.notInBook(.removed)) { try book.delete(recipe) }
        #expect(try testBook.removals().count == 2)
    }

    // MARK: Delete permanently

    @Test func deletingACheeseTheReaderMadePermanentlyDestroysThePageAndWhatIsOnIt() throws {
        let comte = book.addCheese(named: "Comté")
        try fill(comte)
        let brie = book.addCheese(named: "Brie")
        try fill(brie)
        #expect(try saved() == [
            "cheeses": 2, "values": 2, "photos": 6, "originals": 6, "recipes": 4, "tastings": 2,
            "batches": 2, "entries": 2, "removals": 0,
        ])
        let identifier = comte.recordIdentifier
        try book.delete(comte)
        try book.deletePermanently(comte)

        // The values, the recipes and the removal stay.
        #expect(try saved() == [
            "cheeses": 1, "values": 2, "photos": 3, "originals": 3, "recipes": 4, "tastings": 1,
            "batches": 1, "entries": 1, "removals": 1,
        ])
        let snapshot = try book.snapshot()
        #expect(snapshot.cheeses == [brie])
        #expect(snapshot.deletedCount == 0)
        #expect(snapshot.recipes.count == 4)
        #expect(try testBook.removals() == ["remove record:\(identifier.uuidString)"])

        // Another device's copy of the same record, arriving later, is held in Deleted.
        let arrived = testBook.insert(Cheese(name: "Comté", recordIdentifier: identifier))
        #expect(try book.snapshot().cheeses == [brie])
        #expect(try book.snapshot().deletedCheeses == [arrived])
    }

    @Test func deletingAStarterCheesePermanentlyDestroysEveryCopyFoldedIntoIt() throws {
        let keeper = try testBook.starterCheese("cheese.comte", named: "Comté", created: 1)
        let copy = try testBook.starterCheese("cheese.comte", named: "Comté", created: 2)
        copy.mergedIntoIdentifier = keeper.recordIdentifier
        let unfolded = try testBook.starterCheese("cheese.comte", named: "Comté", created: 3)
        try fill(keeper)
        _ = try testBook.addPhoto(to: .tasting(try testBook.addTasting(to: keeper)))
        let copyTasting = testBook.insert(Tasting(date: .now))
        copyTasting.cheese = copy
        _ = try testBook.starterPhoto("photo.comte-1", on: copy)
        let other = try testBook.starterCheese("cheese.brie", named: "Brie", created: 4)
        #expect(try saved()["cheeses"] == 4)

        try book.delete(keeper)
        // Two entries: the keeper with its copy, and the copy no fold has reached yet.
        #expect(Set(try book.snapshot().deletedCheeses.map(\.recordIdentifier)) == [
            keeper.recordIdentifier, unfolded.recordIdentifier,
        ])
        try book.deletePermanently(keeper)

        let after = try saved()
        #expect(after["cheeses"] == 2)
        #expect(after["tastings"] == 0)
        #expect(after["photos"] == 0)
        #expect(after["batches"] == 0)
        #expect(after["values"] == 2)
        #expect(after["recipes"] == 2)
        #expect(try testBook.removals() == ["remove starter:cheese.comte"])
        #expect(try book.snapshot().cheeses == [other])
        #expect(try book.snapshot().deletedCheeses == [unfolded])

        // A device that seeds late brings the cheese again: it lands in Deleted.
        let late = try testBook.starterCheese("cheese.comte", named: "Comté", created: 5)
        #expect(try book.snapshot().cheeses == [other])
        #expect(try book.snapshot().deletedCheeses.count == 2)
        #expect(try book.snapshot().deletedCheeses.contains { $0 === late })
    }

    @Test func deletingARecipePermanentlyUnlinksItsCheesesAndBatches() throws {
        let cheese = book.addCheese()
        let tomme = try testBook.addRecipe(named: "Tomme", kind: .make, for: cheese)
        _ = try testBook.addPhoto(to: .recipe(tomme))
        let batch = try testBook.addBatch(to: cheese, following: tomme)
        try book.delete(tomme)
        try book.deletePermanently(tomme)

        let after = try saved()
        #expect(after["recipes"] == 0)
        #expect(after["photos"] == 0)
        #expect(after["batches"] == 1)
        #expect(after["cheeses"] == 1)
        #expect(batch.recipe == nil)
        #expect(cheese.recipes ?? [] == [])
        #expect(try book.snapshot().deletedCount == 0)
    }

    @Test func emptyingDeletedDestroysEveryPageInItAndNothingElse() throws {
        let kept = book.addCheese(named: "Kept")
        try fill(kept)
        let gone = book.addCheese(named: "Gone")
        try fill(gone)
        let keeper = try testBook.starterCheese("cheese.comte", named: "Comté", created: 1)
        let copy = try testBook.starterCheese("cheese.comte", named: "Comté", created: 2)
        copy.mergedIntoIdentifier = keeper.recordIdentifier
        let setAside = book.addCheese(named: "Archived")
        testBook.insert(Removal(target: setAside.removalTarget, action: .unknown("archive")))
        let setAsideRecipe = try book.addRecipe(named: "Archived dish", kind: .dish)
        testBook.insert(Removal(target: setAsideRecipe.removalTarget, action: .unknown("archive")))
        let goneRecipe = try book.addRecipe(named: "Gone dish", kind: .dish)
        try book.delete(gone)
        try book.delete(keeper)
        try book.delete(goneRecipe)

        try book.emptyDeleted(listedIn: book.snapshot())
        let after = try saved()
        #expect(after["cheeses"] == 2)
        #expect(after["recipes"] == 5)
        #expect(after["tastings"] == 1)
        #expect(after["removals"] == 5)
        let snapshot = try book.snapshot()
        #expect(snapshot.cheeses == [kept])
        #expect(snapshot.deletedCount == 0)
        #expect(try testBook.saved(Cheese.self).map(\.name).sorted() == ["Archived", "Kept"])
        #expect(try testBook.saved(Recipe.self).map(\.name).sorted() == [
            "Archived dish", "Fondue", "Fondue", "Tomme", "Tomme",
        ])
    }

    // MARK: Set aside by a later version

    @Test func aPageSetAsideIsHiddenEverywhereDeletedIncluded() throws {
        let cheese = book.addCheese(named: "Comté")
        let cow = try testBook.addValue(kindKey: "milk", named: "Cow", tickedOn: cheese)
        let recipe = try testBook.addRecipe(named: "Fondue", kind: .dish, for: cheese)
        testBook.insert(Removal(target: cheese.removalTarget, action: .unknown("archive")))
        testBook.insert(Removal(target: recipe.removalTarget, action: .unknown("archive")))

        let snapshot = try book.snapshot()
        #expect(snapshot.cheeses == [])
        #expect(snapshot.recipes == [])
        #expect(snapshot.deletedCheeses == [])
        #expect(snapshot.deletedRecipes == [])
        #expect(snapshot.deletedCount == 0)
        #expect(snapshot.cheeses(tickedWith: cow) == [])
    }

    @Test func aPageSetAsideCanBeNeitherRestoredNorDeletedPermanently() throws {
        let cheese = book.addCheese(named: "Comté")
        let recipe = try book.addRecipe(named: "Fondue", kind: .dish)
        // It was in Deleted here before the later version's record arrived.
        try book.delete(cheese, at: moment(100))
        try book.delete(recipe, at: moment(100))
        testBook.insert(
            Removal(target: cheese.removalTarget, action: .unknown("archive"), createdDate: moment(200))
        )
        testBook.insert(
            Removal(target: recipe.removalTarget, action: .unknown("archive"), createdDate: moment(200))
        )

        #expect(throws: BookError.notInDeleted) { try book.deletePermanently(cheese) }
        #expect(throws: BookError.notInDeleted) { try book.deletePermanently(recipe) }
        #expect(throws: BookError.notInDeleted) { try book.restore(cheese) }
        #expect(throws: BookError.notInDeleted) { try book.restore(recipe) }
        #expect(throws: BookError.notInBook(.setAside)) { try book.delete(cheese) }
        #expect(throws: BookError.notInBook(.setAside)) { try book.delete(recipe) }
        try book.emptyDeleted(listedIn: book.snapshot())
        #expect(try saved()["cheeses"] == 1)
        #expect(try saved()["recipes"] == 1)
        #expect(try testBook.removals().count == 4)
    }

    @Test func aValueSetAsideIsHiddenAndCannotBeDeletedOrRenamed() throws {
        let milk = try testBook.kind("milk")
        let cheese = book.addCheese()
        let cow = try testBook.addValue(kindKey: "milk", named: "Cow", tickedOn: cheese)
        testBook.insert(Removal(target: cow.removalTarget, action: .unknown("archive")))

        let snapshot = try book.snapshot()
        #expect(snapshot.values(ofKind: milk) == [])
        #expect(snapshot.values(tickedOn: cheese) == [])
        #expect(throws: BookError.notInBook(.setAside)) { try book.delete(cow) }
        #expect(throws: BookError.notInBook(.setAside)) { _ = try book.rename(cow, to: "Vache") }
        #expect(cow.name == "Cow")
        #expect(try testBook.removals().count == 1)
    }

    @Test func aStarterPhotoSetAsideIsOutOfTheGalleryAndCannotBeDeletedByItself() throws {
        let comte = try testBook.starterCheese("cheese.comte", named: "Comté")
        let photo = try testBook.starterPhoto("photo.comte-1", on: comte)
        let own = try testBook.addPhoto(to: .cheese(comte))
        testBook.insert(Removal(target: photo.removalTarget, action: .unknown("archive")))

        #expect(try book.snapshot().gallery(of: comte) == [own])
        #expect(throws: BookError.notInBook(.setAside)) { try book.delete(photo) }
        #expect(try saved()["photos"] == 2)
        #expect(try testBook.removals() == ["archive starter:photo.comte-1"])
    }

    // MARK: Values and tags

    @Test func deletingAValueHidesItAndItsTicksAndKeepsItsRecord() throws {
        let milk = try testBook.kind("milk")
        let cheese = book.addCheese()
        let cow = try testBook.addValue(kindKey: "milk", named: "Cow", tickedOn: cheese)
        let goat = try testBook.addValue(kindKey: "milk", named: "Goat", tickedOn: cheese)
        try book.delete(cow)

        let snapshot = try book.snapshot()
        #expect(snapshot.values(ofKind: milk) == [goat])
        #expect(snapshot.values(tickedOn: cheese) == [goat])
        #expect(snapshot.cheeses(tickedWith: cow) == [])
        #expect(try saved()["values"] == 2)
        #expect(try testBook.removals() == ["remove record:\(cow.recordIdentifier.uuidString)"])
        #expect(throws: BookError.notInBook(.removed)) { try book.delete(cow) }

        // Typing the name again makes a new value, ticked on no cheese.
        let typed = try book.value(ofKind: milk, named: "cow")
        #expect(typed !== cow)
        #expect(try book.snapshot().cheeses(tickedWith: typed) == [])
    }

    /// So that a seeded copy that arrives later is hidden too.
    @Test func deletingAValueRemovesEveryCopyKnownToBeFoldedIntoItAndAnyStarterKey() throws {
        let milk = try testBook.kind("milk")
        let typed = testBook.insert(AttributeValue(kindKey: "milk", name: "Cow", createdDate: moment(1)))
        let seeded = testBook.insert(
            try AttributeValue(starterKey: try StarterKey("milk.cow"), name: "Cow", createdDate: moment(2))
        )
        let other = testBook.insert(AttributeValue(kindKey: "milk", name: "cow", createdDate: moment(3)))
        let unknown = testBook.insert(AttributeValue(kindKey: "milk", name: "COW", createdDate: moment(4)))
        seeded.mergedIntoIdentifier = typed.recordIdentifier
        other.mergedIntoIdentifier = seeded.recordIdentifier

        // Deleting a folded copy deletes the value it is shown as.
        try book.delete(other)
        #expect(Set(try testBook.removals()) == [
            "remove record:\(typed.recordIdentifier.uuidString)", "remove starter:milk.cow",
            "remove record:\(other.recordIdentifier.uuidString)",
        ])
        // A removal covers what it names and no more.
        #expect(try book.snapshot().values(ofKind: milk) == [unknown])

        // A seeded copy that arrives later is named by the key, and so is hidden too.
        testBook.insert(try AttributeValue(starterKey: try StarterKey("milk.cow"), name: "Cow"))
        #expect(try book.snapshot().values(ofKind: milk) == [unknown])
    }

    @Test func aValueIsRenamedWhenNoOtherStandingValueOfItsKindHasTheName() throws {
        let milk = try testBook.kind("milk")
        let cow = try book.value(ofKind: milk, named: "Cow")
        let deleted = try book.value(ofKind: milk, named: "Vache")
        try book.delete(deleted)
        _ = try book.value(ofKind: testBook.kind("tag"), named: "vache")

        guard case .renamed = try book.rename(cow, to: "  Vache\n") else {
            Issue.record("the rename was refused")
            return
        }
        #expect(cow.name == "Vache")
        // Changing only its own spelling is a rename like any other.
        guard case .renamed = try book.rename(cow, to: "VACHE") else {
            Issue.record("the respelling was refused")
            return
        }
        #expect(cow.name == "VACHE")
    }

    @Test func aRenameToAnotherStandingValuesNameIsRefusedAndGivesThatValue() throws {
        let milk = try testBook.kind("milk")
        let cow = try book.value(ofKind: milk, named: "Cow")
        let goat = try book.value(ofKind: milk, named: "Goat")
        guard case .refused(let other) = try book.rename(cow, to: " gÖat ") else {
            Issue.record("the rename went through")
            return
        }
        #expect(other === goat)
        #expect(cow.name == "Cow")
        #expect(goat.name == "Goat")
        #expect(try book.snapshot().values(ofKind: milk) == [cow, goat])
    }

    @Test func renamingAFoldedCopyRenamesTheValueItIsShownAs() throws {
        let milk = try testBook.kind("milk")
        let keeper = testBook.insert(AttributeValue(kindKey: "milk", name: "Cow"))
        let copy = testBook.insert(AttributeValue(kindKey: "milk", name: "Cows"))
        copy.mergedIntoIdentifier = keeper.recordIdentifier
        // A copy's own name is not a standing value's, so it is free to take.
        guard case .renamed = try book.rename(copy, to: "cows") else {
            Issue.record("the rename was refused")
            return
        }
        #expect(keeper.name == "cows")
        #expect(copy.name == "Cows")
        #expect(try book.snapshot().values(ofKind: milk) == [keeper])
    }

    @Test func aValueCannotBeRenamedToNothing() throws {
        let cow = try book.value(ofKind: testBook.kind("milk"), named: "Cow")
        #expect(throws: BookError.emptyName) { _ = try book.rename(cow, to: " \n") }
        #expect(cow.name == "Cow")
    }

    // MARK: Single items

    @Test func deletingAStarterPhotoRecordsItAndALaterCopyOfItStaysOutOfTheGallery() throws {
        let comte = try testBook.starterCheese("cheese.comte", named: "Comté")
        let photo = try testBook.starterPhoto("photo.comte-1", on: comte)
        let kept = try testBook.starterPhoto("photo.comte-2", on: comte)
        try book.setDefaultPhoto(photo, of: comte)
        try book.delete(photo)

        #expect(try testBook.removals() == ["remove starter:photo.comte-1"])
        #expect(try saved()["photos"] == 1)
        #expect(try defaultPhoto(of: comte) == nil)
        #expect(try book.snapshot().gallery(of: comte) == [kept])

        // A second copy of the starter set arrives with the photo; the pass will destroy
        // it, and until then the gallery leaves it out.
        let copy = try testBook.starterPhoto("photo.comte-1", on: comte)
        #expect(comte.galleryPhotos.count == 2)
        #expect(try book.snapshot().gallery(of: comte) == [kept])

        // Destroying the copy here is what the pass would do; the removal there is enough.
        try book.delete(copy)
        #expect(try saved()["photos"] == 1)
        #expect(try testBook.removals() == ["remove starter:photo.comte-1"])
    }

    @Test func deletingAPhotoOfTheReadersOwnDestroysItWithItsOriginalAndRecordsNothing() throws {
        let cheese = book.addCheese()
        let photo = try testBook.addPhoto(to: .cheese(cheese))
        let tastingPhoto = try testBook.addPhoto(to: .tasting(try testBook.addTasting(to: cheese)))
        let recipe = try book.addRecipe(kind: .dish)
        let recipePhoto = try testBook.addPhoto(to: .recipe(recipe))
        try book.delete(photo)
        try book.delete(recipePhoto)

        #expect(try saved()["photos"] == 1)
        #expect(try saved()["originals"] == 1)
        #expect(try testBook.removals() == [])
        #expect(try book.snapshot().gallery(of: cheese) == [tastingPhoto])
    }

    @Test func aTastingABatchAndAJournalEntryAreDestroyedAtOnceWithWhatIsOnThem() throws {
        let cheese = book.addCheese()
        let tasting = try testBook.addTasting(to: cheese)
        _ = try testBook.addPhoto(to: .tasting(tasting))
        let batch = try testBook.addBatch(to: cheese)
        let first = try testBook.addJournalEntry(to: batch)
        _ = try testBook.addPhoto(to: .journalEntry(first))
        _ = try testBook.addJournalEntry(to: batch)
        #expect(try saved() == [
            "cheeses": 1, "values": 0, "photos": 2, "originals": 2, "recipes": 0, "tastings": 1,
            "batches": 1, "entries": 2, "removals": 0,
        ])

        try book.delete(first)
        #expect(try saved()["entries"] == 1)
        #expect(try saved()["photos"] == 1)
        try book.delete(tasting)
        #expect(try saved()["tastings"] == 0)
        #expect(try saved()["photos"] == 0)
        try book.delete(batch)
        #expect(try saved() == [
            "cheeses": 1, "values": 0, "photos": 0, "originals": 0, "recipes": 0, "tastings": 0,
            "batches": 0, "entries": 0, "removals": 0,
        ])
    }

    // MARK: A page that is out of the book

    /// A cheese out of the book for each reason there is, with a tasting, a batch with a
    /// journal entry, and a photo already on it.
    private func cheeseOutOfTheBook(_ absence: Absence) throws -> Cheese {
        let home = absence == .anotherContext ? try TestBook() : testBook
        func dressed(_ cheese: Cheese) -> Cheese {
            let tasting = home.insert(Tasting(date: .now))
            tasting.cheese = cheese
            let batch = home.insert(Batch(madeOn: .now))
            batch.cheese = cheese
            let entry = home.insert(JournalEntry(date: .now))
            entry.batch = batch
            home.insert(Photo()).assign(to: .cheese(cheese))
            home.insert(Photo()).assign(to: .tasting(tasting))
            home.insert(Photo()).assign(to: .journalEntry(entry))
            return cheese
        }
        switch absence {
        case .removed:
            let cheese = dressed(home.insert(Cheese(name: "Deleted")))
            home.insert(Removal(target: cheese.removalTarget, action: .remove))
            return cheese
        case .setAside:
            let cheese = dressed(home.insert(Cheese(name: "Set aside")))
            home.insert(Removal(target: cheese.removalTarget, action: .unknown("archive")))
            return cheese
        case .folded:
            let key = try StarterKey("cheese.gouda")
            let keeper = home.insert(try Cheese(starterKey: key, name: "Gouda", createdDate: moment(1)))
            let copy = home.insert(try Cheese(starterKey: key, name: "Gouda", createdDate: moment(2)))
            copy.mergedIntoIdentifier = keeper.recordIdentifier
            return dressed(copy)
        case .notArrived:
            return dressed(home.insert(Cheese(name: "", recordIdentifier: UnsetValue.identifier)))
        case .anotherContext:
            return dressed(home.insert(Cheese(name: "Elsewhere")))
        case .destroyed:
            let cheese = dressed(home.insert(Cheese(name: "Destroyed")))
            home.context.delete(cheese)
            return cheese
        }
    }

    @Test(arguments: [Absence.removed, .folded, .setAside, .notArrived, .anotherContext])
    func nothingIsAddedToTickedOnOrDeletedFromAPageThatIsOutOfTheBook(absence: Absence) throws {
        let cheese = try cheeseOutOfTheBook(absence)
        let tasting = try #require(cheese.tastings?.first)
        let batch = try #require(cheese.batches?.first)
        let entry = try #require(batch.journalEntries?.first)
        let photo = try #require(cheese.photos?.first)
        let tastingPhoto = try #require(tasting.photos?.first)
        let entryPhoto = try #require(entry.photos?.first)
        let cow = try book.value(ofKind: testBook.kind("milk"), named: "Cow")
        let recipe = try book.addRecipe(named: "Tomme", kind: .make)
        let before = try saved()
        let removalsBefore = try testBook.removals()

        let changes: [(String, () throws -> Void)] = [
            ("add a tasting", { try book.addTasting(to: cheese) }),
            ("add a batch", { try book.addBatch(to: cheese) }),
            ("add a journal entry", { try book.addJournalEntry(to: batch) }),
            ("add a recipe", { try book.addRecipe(kind: .dish, for: cheese) }),
            ("link a recipe", { try book.link(recipe, to: cheese) }),
            ("unlink a recipe", { try book.unlink(recipe, from: cheese) }),
            ("set a batch's recipe", { try book.setRecipe(recipe, followedBy: batch) }),
            ("clear a batch's recipe", { try book.setRecipe(nil, followedBy: batch) }),
            ("set the default photo", { try book.setDefaultPhoto(photo, of: cheese) }),
            ("clear the default photo", { try book.setDefaultPhoto(nil, of: cheese) }),
            ("tick", { try book.tick(cow, on: cheese) }),
            ("untick", { try book.untick(cow, on: cheese) }),
            ("delete it", { try book.delete(cheese) }),
            ("delete a photo", { try book.delete(photo) }),
            ("delete a tasting's photo", { try book.delete(tastingPhoto) }),
            ("delete a journal entry's photo", { try book.delete(entryPhoto) }),
            ("make a tasting's photo the default", { try book.setDefaultPhoto(tastingPhoto, of: cheese) }),
            ("delete a tasting", { try book.delete(tasting) }),
            ("delete a batch", { try book.delete(batch) }),
            ("delete a journal entry", { try book.delete(entry) }),
        ]
        for (name, change) in changes {
            #expect(throws: BookError.notInBook(absence), "\(name)") { try change() }
        }
        #expect(try saved() == before)
        #expect(try testBook.removals() == removalsBefore)
        #expect(cheese.attributeValues ?? [] == [])
        #expect(cheese.recipes ?? [] == [])
        #expect(cheese.defaultPhotoIdentifier == nil)
    }

    @Test(arguments: [Absence.removed, .setAside, .notArrived, .anotherContext])
    func aRecipeThatIsOutOfTheBookIsNotLinkedFollowedOrChanged(absence: Absence) throws {
        let home = absence == .anotherContext ? try TestBook() : testBook
        let recipe = home.insert(
            Recipe(
                name: "Tomme",
                kind: .make,
                recordIdentifier: absence == .notArrived ? UnsetValue.identifier : UUID()
            )
        )
        let photo = home.insert(Photo())
        photo.assign(to: .recipe(recipe))
        if absence == .removed {
            home.insert(Removal(target: recipe.removalTarget, action: .remove))
        }
        if absence == .setAside {
            home.insert(Removal(target: recipe.removalTarget, action: .unknown("archive")))
        }
        let cheese = book.addCheese()
        let batch = try book.addBatch(to: cheese)

        let changes: [(String, () throws -> Void)] = [
            ("link", { try book.link(recipe, to: cheese) }),
            ("unlink", { try book.unlink(recipe, from: cheese) }),
            ("follow", { try book.setRecipe(recipe, followedBy: batch) }),
            ("set the default photo", { try book.setDefaultPhoto(photo, of: recipe) }),
            ("delete it", { try book.delete(recipe) }),
            ("delete a photo", { try book.delete(photo) }),
        ]
        for (name, change) in changes {
            #expect(throws: BookError.notInBook(absence), "\(name)") { try change() }
        }
        #expect(cheese.recipes ?? [] == [])
        #expect(batch.recipe == nil)
        #expect(recipe.defaultPhotoIdentifier == nil)
    }

    /// The text of a page is edited on the record, and an edit made on another device
    /// while the page was in Deleted here has to be kept.
    @Test func thePageInDeletedKeepsAChangeToItsTextAndComesBackWithIt() throws {
        let cheese = book.addCheese(named: "Comte")
        try book.delete(cheese, at: moment(100))
        cheese.rename(to: "Comté")
        #expect(try book.snapshot().deletedCheeses.map(\.name) == ["Comté"])
        try book.restore(cheese, at: moment(200))
        #expect(try book.snapshot().cheeses.map(\.name) == ["Comté"])
    }

    // MARK: Emptying Deleted is for the list the reader saw

    /// The reader confirms the list they were shown, and a removal made on another
    /// device can arrive between the list and the confirmation.
    @Test func emptyingDeletedKeepsAPageThatCameIntoDeletedAfterTheListWasShown() throws {
        let listed = book.addCheese(named: "Listed")
        let listedRecipe = try book.addRecipe(named: "Listed dish", kind: .dish)
        let late = book.addCheese(named: "Deleted elsewhere")
        _ = try testBook.addTasting(to: late)
        let lateRecipe = try book.addRecipe(named: "Dish deleted elsewhere", kind: .dish)
        try book.delete(listed)
        try book.delete(listedRecipe)
        let shown = try book.snapshot()
        #expect(shown.deletedCount == 2)
        testBook.insert(Removal(target: late.removalTarget, action: .remove))
        testBook.insert(Removal(target: lateRecipe.removalTarget, action: .remove))

        try book.emptyDeleted(listedIn: shown)
        let after = try saved()
        #expect(after["cheeses"] == 1)
        #expect(after["recipes"] == 1)
        #expect(after["tastings"] == 1)
        let now = try book.snapshot()
        #expect(now.deletedCheeses == [late])
        #expect(now.deletedRecipes == [lateRecipe])
    }

    @Test func emptyingDeletedKeepsAPageRestoredOrSetAsideAfterTheListWasShown() throws {
        let gone = book.addCheese(named: "Gone")
        let restored = book.addCheese(named: "Restored")
        let restoredRecipe = try book.addRecipe(named: "Restored dish", kind: .dish)
        let archived = book.addCheese(named: "Archived")
        let archivedRecipe = try book.addRecipe(named: "Archived dish", kind: .dish)
        for cheese in [gone, restored, archived] { try book.delete(cheese, at: moment(100)) }
        for recipe in [restoredRecipe, archivedRecipe] { try book.delete(recipe, at: moment(100)) }
        let shown = try book.snapshot()
        #expect(shown.deletedCount == 5)
        try book.restore(restored, at: moment(200))
        try book.restore(restoredRecipe, at: moment(200))
        testBook.setAside(archived.removalTarget, at: moment(200))
        testBook.setAside(archivedRecipe.removalTarget, at: moment(200))

        try book.emptyDeleted(listedIn: shown)
        try testBook.context.save()
        #expect(try testBook.saved(Cheese.self).map(\.name).sorted() == ["Archived", "Restored"])
        #expect(try testBook.saved(Recipe.self).map(\.name).sorted() == ["Archived dish", "Restored dish"])
        let now = try book.snapshot()
        #expect(now.cheeses == [restored])
        #expect(now.recipes == [restoredRecipe])
        #expect(now.deletedCount == 0)
    }

    /// A late device's copy of a starter cheese may carry notes, and was not in the
    /// entry the reader confirmed.
    @Test func emptyingDeletedKeepsACopyFoldedIntoAListedPageAfterTheListWasShown() throws {
        let keeper = try testBook.starterCheese(created: 1)
        let known = try testBook.starterCheese(created: 2)
        known.mergedIntoIdentifier = keeper.recordIdentifier
        try book.delete(keeper)
        let shown = try book.snapshot()
        #expect(shown.deletedCheeses == [keeper])
        let late = try testBook.starterCheese(created: 3)
        late.mergedIntoIdentifier = keeper.recordIdentifier
        let tasting = testBook.insert(Tasting(date: .now))
        tasting.cheese = late

        try book.emptyDeleted(listedIn: shown)
        let after = try saved()
        #expect(after["cheeses"] == 1)
        #expect(after["tastings"] == 1)
        #expect(try book.snapshot().deletedCheeses == [late])
    }

    @Test func emptyingDeletedPassesOverAPageAlreadyDestroyedAndRefusesAListFromAnotherBook() throws {
        let kept = book.addCheese(named: "Kept")
        let cheese = book.addCheese(named: "Gone")
        let recipe = try book.addRecipe(named: "Gone dish", kind: .dish)
        try book.delete(cheese)
        try book.delete(recipe)
        let shown = try book.snapshot()
        try book.deletePermanently(cheese)
        try book.deletePermanently(recipe)

        // Before the save and after it.
        try book.emptyDeleted(listedIn: shown)
        #expect(try saved()["cheeses"] == 1)
        try book.emptyDeleted(listedIn: shown)
        #expect(try saved()["cheeses"] == 1)
        #expect(try book.snapshot().cheeses == [kept])

        let elsewhere = try TestBook()
        try elsewhere.book.delete(elsewhere.addCheese())
        #expect(throws: BookError.notInBook(.anotherContext)) {
            try book.emptyDeleted(listedIn: elsewhere.book.snapshot())
        }
        #expect(try elsewhere.book.snapshot().deletedCount == 1)
    }

    // MARK: A photo set aside goes with what it is on

    /// The reader asked for the tasting, the entry or the batch to go, with all that is
    /// on it. The later version's record of the photo stays.
    @Test func aPhotoSetAsideGoesWithTheTastingEntryOrBatchItIsOn() throws {
        let cheese = book.addCheese()
        let tasting = try testBook.addTasting(to: cheese)
        let batch = try testBook.addBatch(to: cheese)
        let first = try testBook.addJournalEntry(to: batch)
        let second = try testBook.addJournalEntry(to: batch)
        let photos = [
            try testBook.addPhoto(to: .tasting(tasting)), try testBook.addPhoto(to: .journalEntry(first)),
            try testBook.addPhoto(to: .journalEntry(second)),
        ]
        for photo in photos {
            testBook.setAside(photo.removalTarget)
            #expect(throws: BookError.notInBook(.setAside)) { try book.delete(photo) }
        }
        #expect(try book.snapshot().gallery(of: cheese) == [])
        #expect(try saved()["photos"] == 3)

        try book.delete(tasting)
        #expect(try saved()["photos"] == 2)
        try book.delete(first)
        #expect(try saved()["photos"] == 1)
        try book.delete(batch)
        let after = try saved()
        #expect(after["photos"] == 0)
        #expect(after["originals"] == 0)
        #expect(after["removals"] == 3)
    }

    @Test func aPhotoSetAsideGoesWithItsPageWhenThePageIsDeletedPermanently() throws {
        let comte = try testBook.starterCheese()
        let ofComte = try testBook.starterPhoto("photo.comte-1", on: comte)
        let recipe = try book.addRecipe(named: "Fondue", kind: .dish)
        let ofRecipe = try testBook.addPhoto(to: .recipe(recipe))
        testBook.setAside(ofComte.removalTarget, at: moment(100))
        testBook.setAside(ofRecipe.removalTarget, at: moment(100))
        let recipeTarget = recipe.removalTarget.storedForm
        let photoTarget = ofRecipe.removalTarget.storedForm
        try book.delete(comte, at: moment(200))
        try book.delete(recipe, at: moment(200))

        try book.deletePermanently(comte)
        #expect(try saved()["photos"] == 1)
        try book.emptyDeleted(listedIn: book.snapshot())
        let after = try saved()
        #expect(after["photos"] == 0)
        #expect(after["recipes"] == 0)
        #expect(Set(try testBook.removals()) == [
            "archive starter:photo.comte-1", "archive \(photoTarget)", "remove starter:cheese.comte",
            "remove \(recipeTarget)",
        ])
    }

    // MARK: Destroyed, and not yet saved

    @Test func aPageDestroyedAndNotYetSavedIsRefusedEverything() throws {
        let made = book.addCheese(named: "Tomme")
        let madeIdentifier = made.recordIdentifier
        let recipe = try book.addRecipe(named: "Fondue", kind: .dish)
        let kept = book.addCheese(named: "Kept")
        try testBook.context.save()
        try book.delete(made, at: moment(10))
        try book.delete(recipe, at: moment(10))
        try book.deletePermanently(made)
        try book.deletePermanently(recipe)

        let destroyed = BookError.notInBook(.destroyed)
        #expect(throws: destroyed) { try book.restore(made, at: moment(20)) }
        #expect(throws: destroyed) { try book.restore(recipe, at: moment(20)) }
        #expect(throws: destroyed) { try book.deletePermanently(made) }
        #expect(throws: destroyed) { try book.deletePermanently(recipe) }
        #expect(throws: destroyed) { try book.delete(made) }
        #expect(throws: destroyed) { try book.addTasting(to: made) }
        #expect(throws: destroyed) { try book.link(recipe, to: kept) }
        #expect(try testBook.datedRemovals().map { $0.suffix(5) } == ["@10.0", "@10.0"])

        // Once saved, a destroyed record belongs to no context.
        try testBook.context.save()
        #expect(throws: BookError.notInBook(.anotherContext)) { try book.restore(made) }
        #expect(throws: BookError.notInBook(.anotherContext)) { try book.restore(recipe) }
        #expect(try testBook.removals().count == 2)

        // The page as another device still has it lands in Deleted, not in the book.
        let arrived = testBook.insert(Cheese(name: "Tomme", recordIdentifier: madeIdentifier))
        let snapshot = try book.snapshot()
        #expect(snapshot.cheeses == [kept])
        #expect(snapshot.deletedCheeses == [arrived])
    }

    // MARK: Not arrived

    @Test func aPhotoTastingBatchOrEntryThatHasNotArrivedIsNotShownAndCannotBeDeleted() throws {
        let cheese = book.addCheese()
        let photo = testBook.insert(Photo(recordIdentifier: UnsetValue.identifier))
        photo.assign(to: .cheese(cheese))
        let tasting = testBook.insert(Tasting(date: .now, createdDate: UnsetValue.date))
        tasting.cheese = cheese
        let ofTasting = testBook.insert(Photo())
        ofTasting.assign(to: .tasting(tasting))
        let batch = testBook.insert(Batch(madeOn: .now, recordIdentifier: UnsetValue.identifier))
        batch.cheese = cheese
        let entry = testBook.insert(JournalEntry(date: .now))
        entry.batch = batch
        let ofEntry = testBook.insert(Photo())
        ofEntry.assign(to: .journalEntry(entry))
        let arrivedBatch = try book.addBatch(to: cheese)
        let lateEntry = testBook.insert(JournalEntry(date: .now, recordIdentifier: UnsetValue.identifier))
        lateEntry.batch = arrivedBatch
        let ofLateEntry = testBook.insert(Photo())
        ofLateEntry.assign(to: .journalEntry(lateEntry))
        let before = try saved()

        let snapshot = try book.snapshot()
        #expect(snapshot.gallery(of: cheese) == [])
        #expect(snapshot.tastings(of: cheese) == [])
        #expect(snapshot.batches(of: cheese) == [arrivedBatch])
        #expect(snapshot.journalEntries(of: arrivedBatch) == [])
        #expect(try snapshot.contents(groupedBy: .alphabetical).flatMap(\.rows).map(\.batchCount) == [1])

        let notArrived = BookError.notInBook(.notArrived)
        #expect(throws: notArrived) { try book.delete(photo) }
        #expect(throws: notArrived) { try book.delete(tasting) }
        #expect(throws: notArrived) { try book.delete(batch) }
        #expect(throws: notArrived) { try book.delete(entry) }
        #expect(throws: notArrived) { try book.delete(lateEntry) }
        #expect(throws: notArrived) { try book.addJournalEntry(to: batch) }
        #expect(throws: notArrived) { try book.setRecipe(nil, followedBy: batch) }
        #expect(throws: notArrived) { try book.setDefaultPhoto(photo, of: cheese) }
        // Arrived themselves, on something that has not: no gallery holds them yet.
        for unplaced in [ofTasting, ofEntry, ofLateEntry] {
            #expect(throws: BookError.photoNotInGallery) { try book.setDefaultPhoto(unplaced, of: cheese) }
        }
        #expect(try saved() == before)
    }

    /// Its page cannot be asked whether it is in the book, and the deletion is recorded
    /// and made all the same.
    @Test func aStarterPhotoWhoseOwnerHasNotArrivedIsDeletedAndRecorded() throws {
        let unowned = testBook.insert(try Photo(starterKey: try StarterKey("photo.comte-1")))
        let ofTasting = testBook.insert(try Photo(starterKey: try StarterKey("photo.comte-2")))
        ofTasting.assign(to: .tasting(testBook.insert(Tasting(date: .now))))
        try book.delete(unowned, at: moment(40))
        try book.delete(ofTasting, at: moment(50))
        #expect(try testBook.datedRemovals() == [
            "remove starter:photo.comte-1 @40.0", "remove starter:photo.comte-2 @50.0",
        ])
        #expect(try saved()["photos"] == 0)
    }

    @Test func aRecipeThatHasNotArrivedIsNotInDeletedWhateverARemovalNames() throws {
        let recipe = testBook.insert(
            Recipe(name: "Half arrived", kind: .dish, recordIdentifier: UnsetValue.identifier)
        )
        testBook.insert(Removal(target: recipe.removalTarget, action: .remove))
        let shown = try book.snapshot()
        #expect(shown.deletedRecipes == [])
        #expect(shown.deletedCount == 0)
        #expect(throws: BookError.notInBook(.notArrived)) { try book.deletePermanently(recipe) }
        #expect(throws: BookError.notInBook(.notArrived)) { try book.restore(recipe) }
        try book.emptyDeleted(listedIn: shown)
        #expect(try saved()["recipes"] == 1)
    }

    // MARK: Handed a copy, and the dates given

    @Test func aFoldedCopyStandsForItsWholeEntryInDeleted() throws {
        let keeper = try testBook.starterCheese(created: 1)
        let copy = try testBook.starterCheese(created: 2)
        copy.mergedIntoIdentifier = keeper.recordIdentifier
        let brie = try testBook.starterCheese("cheese.brie", named: "Brie", created: 3)
        try book.delete(keeper, at: moment(10))

        try book.restore(copy, at: moment(20))
        #expect(try book.snapshot().cheeses == [brie, keeper])
        try book.delete(keeper, at: moment(30))
        try book.deletePermanently(copy)
        #expect(try saved()["cheeses"] == 1)
        #expect(try testBook.saved(Cheese.self).map(\.name) == ["Brie"])
    }

    @Test func aDeletionOrARestoreCarriesTheDateItWasGiven() throws {
        let cheese = book.addCheese()
        let recipe = try book.addRecipe(kind: .dish)
        let cow = try book.value(ofKind: testBook.kind("milk"), named: "Cow")
        let cheeseTarget = cheese.removalTarget.storedForm
        let recipeTarget = recipe.removalTarget.storedForm
        let cowTarget = cow.removalTarget.storedForm
        try book.delete(cheese, at: moment(100))
        try book.delete(recipe, at: moment(200))
        try book.restore(cheese, at: moment(300))
        try book.restore(recipe, at: moment(400))
        try book.delete(cow, at: moment(500))
        #expect(try testBook.datedRemovals() == [
            "remove \(cheeseTarget) @100.0", "remove \(recipeTarget) @200.0", "restore \(cheeseTarget) @300.0",
            "restore \(recipeTarget) @400.0", "remove \(cowTarget) @500.0",
        ])
    }

    /// Two can have one name until the next pass folds them; the keeper-to-be is given.
    @Test func aRefusedRenameGivesTheFirstCreatedOfTwoValuesThatHaveTheName() throws {
        let second = testBook.insert(AttributeValue(kindKey: "milk", name: "goat", createdDate: moment(2)))
        let first = testBook.insert(AttributeValue(kindKey: "milk", name: "Goat", createdDate: moment(1)))
        let third = testBook.insert(AttributeValue(kindKey: "milk", name: "GOAT", createdDate: moment(3)))
        let cow = try book.value(ofKind: testBook.kind("milk"), named: "Cow")
        guard case .refused(let other) = try book.rename(cow, to: "gOAT") else {
            Issue.record("the rename went through")
            return
        }
        #expect(other === first)
        #expect([second, third].allSatisfy { $0 !== other })
    }

    /// The app's context saves by itself, a moment after a change. Until it has, what
    /// was deleted is already gone from what a page lists.
    @Test func aSingleItemDeletedAndNotYetSavedIsNoLongerListed() throws {
        let cheese = book.addCheese()
        let tasting = try testBook.addTasting(to: cheese)
        let batch = try testBook.addBatch(to: cheese)
        let entry = try testBook.addJournalEntry(to: batch)
        let keptBatch = try testBook.addBatch(to: cheese)
        let keptEntry = try testBook.addJournalEntry(to: keptBatch)
        let goneEntry = try testBook.addJournalEntry(to: keptBatch)
        let photo = try testBook.addPhoto(to: .cheese(cheese))
        let ofTasting = try testBook.addPhoto(to: .tasting(tasting))
        let ofEntry = try testBook.addPhoto(to: .journalEntry(entry))
        let ofKeptEntry = try testBook.addPhoto(to: .journalEntry(keptEntry))
        let recipe = try book.addRecipe(named: "Fondue", kind: .dish)
        let ofRecipe = try testBook.addPhoto(to: .recipe(recipe))
        try testBook.context.save()
        #expect(try book.snapshot().gallery(of: cheese).count == 4)

        try book.delete(photo)
        try book.delete(ofRecipe)
        try book.delete(tasting)
        try book.delete(batch)
        try book.delete(goneEntry)
        let snapshot = try book.snapshot()
        #expect(snapshot.tastings(of: cheese) == [])
        #expect(snapshot.batches(of: cheese) == [keptBatch])
        #expect(snapshot.journalEntries(of: keptBatch) == [keptEntry])
        #expect(snapshot.gallery(of: cheese) == [ofKeptEntry])
        #expect(snapshot.photos(of: keptEntry) == [ofKeptEntry])
        #expect(snapshot.gallery(of: recipe) == [])
        let row = try #require(try snapshot.contents(groupedBy: .alphabetical).first?.rows.first)
        #expect(row.tastingCount == 0)
        #expect(row.batchCount == 1)
        // What was on a deleted tasting or batch is destroyed with it, at once.
        for gone in [ofTasting, ofEntry] {
            #expect(throws: BookError.notInBook(.destroyed)) { try book.setDefaultPhoto(gone, of: cheese) }
        }
    }

    @Test func searchDoesNotReadAJournalWhoseBatchIsDeletedOrHasNotArrived() throws {
        let cheese = book.addCheese()
        let deleted = try testBook.addBatch(to: cheese)
        try testBook.addJournalEntry(to: deleted).text = "curdling"
        let late = testBook.insert(Batch(madeOn: .now, recordIdentifier: UnsetValue.identifier))
        late.cheese = cheese
        let entry = testBook.insert(JournalEntry(date: .now))
        entry.batch = late
        entry.text = "curdling"
        let kept = try testBook.addJournalEntry(to: try testBook.addBatch(to: cheese))
        kept.text = "pressing"
        try testBook.context.save()
        try book.delete(deleted)

        let index = try SearchIndex(book.snapshot())
        #expect(index.results(for: "curdling").isEmpty)
        #expect(index.results(for: "pressing").map(\.matches) == [[.journalEntry(kept)]])
    }
}
