import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

/// What goes with a record when it is destroyed, and what is only unlinked: the last
/// column of the data model table in docs/design.md, one test for each row.
struct DeleteRuleTests {
    /// One cheese with one of everything a page can hold, and a recipe with a photo.
    struct FullPage {
        let book: TestBook
        let cheese: Cheese
        let milk: AttributeValue
        let tag: AttributeValue
        let recipe: Recipe
        let cheesePhoto: Photo
        let recipePhoto: Photo
        let tasting: Tasting
        let tastingPhoto: Photo
        let batch: Batch
        let entry: JournalEntry
        let entryPhoto: Photo

        // Read before anything is destroyed: a destroyed record is not to be asked.
        let cheesePhotoIdentifier: UUID
        let recipePhotoIdentifier: UUID
        let tastingPhotoIdentifier: UUID
        let entryPhotoIdentifier: UUID

        init() throws {
            book = try TestBook()
            cheese = book.addCheese()
            milk = try book.addValue(kindKey: "milk", named: "Cow", tickedOn: cheese)
            tag = try book.addValue(kindKey: "tag", named: "favorite", tickedOn: cheese)
            recipe = try book.addRecipe(named: "Farmhouse Comté", kind: .make, for: cheese)
            cheesePhoto = try book.addPhoto(to: .cheese(cheese))
            cheese.defaultPhotoIdentifier = cheesePhoto.recordIdentifier
            recipePhoto = try book.addPhoto(to: .recipe(recipe))
            recipe.defaultPhotoIdentifier = recipePhoto.recordIdentifier
            tasting = try book.addTasting(to: cheese)
            tastingPhoto = try book.addPhoto(to: .tasting(tasting))
            batch = try book.addBatch(to: cheese, following: recipe)
            entry = try book.addJournalEntry(to: batch)
            entryPhoto = try book.addPhoto(to: .journalEntry(entry))
            cheesePhotoIdentifier = cheesePhoto.recordIdentifier
            recipePhotoIdentifier = recipePhoto.recordIdentifier
            tastingPhotoIdentifier = tastingPhoto.recordIdentifier
            entryPhotoIdentifier = entryPhoto.recordIdentifier
            try book.context.save()
        }

        func destroy(_ record: any PersistentModel) throws {
            book.context.delete(record)
            try book.context.save()
        }

        /// The identifiers of the photos left in the store, and of the photos their
        /// originals belong to; the two are the same while no original is orphaned.
        func photosLeft() throws -> (photos: Set<UUID>, withOriginals: Set<UUID>) {
            let photos = try book.saved(Photo.self).map(\.recordIdentifier)
            let originals = try book.saved(PhotoOriginal.self)
                .compactMap(\.photo?.recordIdentifier)
            #expect(try book.saved(PhotoOriginal.self).count == originals.count)
            return (Set(photos), Set(originals))
        }
    }

    @Test func theFullPageIsSavedWhole() throws {
        let page = try FullPage()
        let all: Set = [
            page.cheesePhotoIdentifier, page.recipePhotoIdentifier,
            page.tastingPhotoIdentifier, page.entryPhotoIdentifier,
        ]
        let left = try page.photosLeft()
        #expect(left.photos == all)
        #expect(left.withOriginals == all)

        let cheese = try #require(try page.book.saved(Cheese.self).first)
        #expect(cheese.attributeValues?.count == 2)
        #expect(cheese.recipes?.count == 1)
        #expect(cheese.photos?.count == 1)
        #expect(try defaultPhoto(of: cheese)?.recordIdentifier == page.cheesePhotoIdentifier)
        #expect(cheese.tastings?.count == 1)
        #expect(cheese.batches?.count == 1)
        #expect(cheese.batches?.first?.recipe?.name == "Farmhouse Comté")
        #expect(cheese.batches?.first?.journalEntries?.count == 1)
    }

    @Test func aCheeseTakesItsPhotosTastingsAndBatchesAndLeavesItsValuesAndRecipes() throws {
        let page = try FullPage()
        try page.destroy(page.cheese)

        #expect(try page.book.saved(Cheese.self).isEmpty)
        #expect(try page.book.saved(Tasting.self).isEmpty)
        #expect(try page.book.saved(Batch.self).isEmpty)
        #expect(try page.book.saved(JournalEntry.self).isEmpty)
        // Its own photo and those of its tasting and journal entry, originals included.
        let left = try page.photosLeft()
        #expect(left.photos == [page.recipePhotoIdentifier])
        #expect(left.withOriginals == left.photos)

        let values = try page.book.saved(AttributeValue.self)
        #expect(Set(values.map(\.name)) == ["Cow", "favorite"])
        #expect(values.allSatisfy { $0.cheeses?.isEmpty == true })
        let recipe = try #require(try page.book.saved(Recipe.self).first)
        #expect(recipe.cheeses?.isEmpty == true)
        #expect(recipe.batches?.isEmpty == true)
    }

    @Test func anAttributeValueLeavesItsCheesesUnticked() throws {
        let page = try FullPage()
        try page.destroy(page.milk)

        let cheese = try #require(try page.book.saved(Cheese.self).first)
        #expect(cheese.attributeValues?.map(\.name) == ["favorite"])
    }

    @Test func aPhotoTakesItsOriginalAndLeavesItsOwnerWithoutADefault() throws {
        let page = try FullPage()
        try page.destroy(page.cheesePhoto)
        try page.destroy(page.recipePhoto)

        let left = try page.photosLeft()
        #expect(
            left.photos
                == [page.tastingPhotoIdentifier, page.entryPhotoIdentifier]
        )
        #expect(left.withOriginals == left.photos)
        let cheese = try #require(try page.book.saved(Cheese.self).first)
        #expect(cheese.photos?.isEmpty == true)
        #expect(try defaultPhoto(of: cheese) == nil)
        let recipe = try #require(try page.book.saved(Recipe.self).first)
        #expect(recipe.photos?.isEmpty == true)
        #expect(try defaultPhoto(of: recipe) == nil)
    }

    @Test func anOriginalTakesNothingWithIt() throws {
        let page = try FullPage()
        let original = try #require(page.cheesePhoto.original)
        try page.destroy(original)

        #expect(try page.book.saved(PhotoOriginal.self).count == 3)
        let photos = try page.book.saved(Photo.self)
        #expect(photos.count == 4)
        #expect(photos.filter { $0.original == nil }.map(\.recordIdentifier)
            == [page.cheesePhotoIdentifier])
    }

    @Test func aRecipeTakesItsPhotosAndLeavesItsCheesesAndBatches() throws {
        let page = try FullPage()
        try page.destroy(page.recipe)

        #expect(try page.book.saved(Recipe.self).isEmpty)
        let left = try page.photosLeft()
        #expect(!left.photos.contains(page.recipePhotoIdentifier))
        #expect(left.photos.count == 3)
        #expect(left.withOriginals == left.photos)
        let cheese = try #require(try page.book.saved(Cheese.self).first)
        #expect(cheese.recipes?.isEmpty == true)
        let batch = try #require(try page.book.saved(Batch.self).first)
        #expect(batch.recipe == nil)
        #expect(batch.cheese?.recordIdentifier == cheese.recordIdentifier)
    }

    @Test func aTastingTakesItsPhotosAndLeavesItsCheese() throws {
        let page = try FullPage()
        // The page's default picture may be one from a tasting.
        page.cheese.defaultPhotoIdentifier = page.tastingPhotoIdentifier
        try page.book.context.save()
        try page.destroy(page.tasting)

        #expect(try page.book.saved(Tasting.self).isEmpty)
        let left = try page.photosLeft()
        #expect(!left.photos.contains(page.tastingPhotoIdentifier))
        #expect(left.photos.count == 3)
        #expect(left.withOriginals == left.photos)
        let cheese = try #require(try page.book.saved(Cheese.self).first)
        #expect(cheese.tastings?.isEmpty == true)
        #expect(try defaultPhoto(of: cheese) == nil)
        #expect(cheese.photos?.count == 1)
    }

    @Test func aBatchTakesItsJournalAndLeavesItsCheeseAndRecipe() throws {
        let page = try FullPage()
        try page.destroy(page.batch)

        #expect(try page.book.saved(Batch.self).isEmpty)
        #expect(try page.book.saved(JournalEntry.self).isEmpty)
        // The entry's photo went with the entry.
        let left = try page.photosLeft()
        #expect(!left.photos.contains(page.entryPhotoIdentifier))
        #expect(left.photos.count == 3)
        #expect(left.withOriginals == left.photos)
        let cheese = try #require(try page.book.saved(Cheese.self).first)
        #expect(cheese.batches?.isEmpty == true)
        let recipe = try #require(try page.book.saved(Recipe.self).first)
        #expect(recipe.batches?.isEmpty == true)
    }

    @Test func aJournalEntryTakesItsPhotosAndLeavesItsBatch() throws {
        let page = try FullPage()
        try page.destroy(page.entry)

        #expect(try page.book.saved(JournalEntry.self).isEmpty)
        let left = try page.photosLeft()
        #expect(!left.photos.contains(page.entryPhotoIdentifier))
        #expect(left.photos.count == 3)
        #expect(left.withOriginals == left.photos)
        let batch = try #require(try page.book.saved(Batch.self).first)
        #expect(batch.journalEntries?.isEmpty == true)
    }

    /// Nothing links to a removal or a receipt, so nothing can take one with it.
    @Test func removalsAndReceiptsOutliveThePageTheyAreAbout() throws {
        let page = try FullPage()
        let target = RemovalTarget.record(page.cheese.recordIdentifier)
        page.book.context.insert(Removal(target: target, action: .remove))
        page.book.context.insert(StarterReceipt(starterVersion: 1))
        try page.destroy(page.cheese)
        try page.destroy(page.recipe)

        #expect(try page.book.saved(Removal.self).map(\.target) == [target.storedForm])
        #expect(try page.book.saved(StarterReceipt.self).count == 1)
    }
}
