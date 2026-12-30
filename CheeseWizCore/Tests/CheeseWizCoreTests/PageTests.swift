import Foundation
import Testing

@testable import CheeseWizCore

/// Turning pages, the page the app opens on, and what a row shows of a page.
struct PageTests {
    let testBook: TestBook
    let book: Book

    init() throws {
        testBook = try TestBook()
        book = testBook.book
    }

    private func starterCopies() throws -> (keeper: Cheese, copy: Cheese) {
        let key = try StarterKey("cheese.gouda")
        let keeper = testBook.insert(
            try Cheese(starterKey: key, name: "Gouda", createdDate: moment(1))
        )
        let copy = testBook.insert(
            try Cheese(starterKey: key, name: "Gouda", createdDate: moment(2))
        )
        copy.mergedIntoIdentifier = keeper.recordIdentifier
        return (keeper, copy)
    }

    // MARK: Turning pages

    @Test func pagesAreNumberedFromOneInPageOrderAndTurnBothWays() throws {
        let zamorano = book.addCheese(named: "Zamorano")
        let brie = book.addCheese(named: "brie")
        let comte = book.addCheese(named: "Comté")
        let snapshot = try book.snapshot()

        #expect([brie, comte, zamorano].map(snapshot.pageNumber(of:)) == [1, 2, 3])
        #expect(snapshot.page(after: brie) === comte)
        #expect(snapshot.page(after: comte) === zamorano)
        #expect(snapshot.page(after: zamorano) == nil)
        #expect(snapshot.page(before: zamorano) === comte)
        #expect(snapshot.page(before: comte) === brie)
        #expect(snapshot.page(before: brie) == nil)
    }

    @Test func aCheeseThatIsNotAPageHasNoNumberAndNoNeighbors() throws {
        book.addCheese(named: "Brie")
        book.addCheese(named: "Zamorano")
        let deleted = book.addCheese(named: "Comté")
        try book.delete(deleted)
        let copies = try starterCopies()
        let snapshot = try book.snapshot()

        for cheese in [deleted, copies.copy] {
            #expect(snapshot.pageNumber(of: cheese) == nil)
            #expect(snapshot.page(after: cheese) == nil)
            #expect(snapshot.page(before: cheese) == nil)
        }
        #expect(snapshot.pageNumber(of: copies.keeper) == 2)
        #expect(snapshot.cheeses.count == 3)
    }

    @Test func thePageThatShowsACheeseIsItsKeepersAndNoneWhileItIsInDeleted() throws {
        let copies = try starterCopies()
        let deleted = book.addCheese(named: "Comté")
        try book.delete(deleted)
        let snapshot = try book.snapshot()
        #expect(snapshot.page(showing: copies.keeper) === copies.keeper)
        #expect(snapshot.page(showing: copies.copy) === copies.keeper)
        #expect(snapshot.page(showing: deleted) == nil)
    }

    // MARK: The page the app opens on

    @Test func anEmptyBookOpensOnContents() throws {
        #expect(try book.snapshot().opening(lastRead: nil) == .contents)
        #expect(try book.snapshot().opening(lastRead: UUID()) == .contents)
        try book.delete(book.addCheese())
        #expect(try book.snapshot().opening(lastRead: nil) == .contents)
    }

    @Test func theBookOpensOnThePageLastReadOrOnPageOne() throws {
        let zamorano = book.addCheese(named: "Zamorano")
        let brie = book.addCheese(named: "Brie")
        let snapshot = try book.snapshot()
        #expect(snapshot.opening(lastRead: zamorano.recordIdentifier) == .page(zamorano))
        #expect(snapshot.opening(lastRead: nil) == .page(brie))
        // A page read on this device and since destroyed, here or on another.
        #expect(snapshot.opening(lastRead: UUID()) == .page(brie))
    }

    @Test func aLastReadPageThatWasFoldedOpensOnItsKeeperAndOneInDeletedOnPageOne() throws {
        let brie = book.addCheese(named: "Brie")
        let copies = try starterCopies()
        let deleted = book.addCheese(named: "Comté")
        try book.delete(deleted)
        let setAside = book.addCheese(named: "Tomme")
        testBook.insert(Removal(target: setAside.removalTarget, action: .unknown("archive")))
        let snapshot = try book.snapshot()

        #expect(snapshot.opening(lastRead: copies.copy.recordIdentifier) == .page(copies.keeper))
        #expect(snapshot.opening(lastRead: deleted.recordIdentifier) == .page(brie))
        #expect(snapshot.opening(lastRead: setAside.recordIdentifier) == .page(brie))
    }

    // MARK: Recipes and their cheeses

    @Test func aCheesesRecipesAreThoseInTheBookByNameAndARecipesCheesesThePagesInPageOrder() throws {
        let comte = book.addCheese(named: "Comté")
        let brie = book.addCheese(named: "Brie")
        let gone = book.addCheese(named: "Abondance")
        let tart = try testBook.addRecipe(named: "Tart", kind: .dish, for: comte)
        let fondue = try testBook.addRecipe(named: "fondue", kind: .dish, for: comte)
        let aligot = try testBook.addRecipe(named: "Aligot", kind: .dish, for: comte)
        let deleted = try testBook.addRecipe(named: "Gratin", kind: .dish, for: comte)
        try book.link(fondue, to: brie)
        try book.link(fondue, to: gone)
        try book.delete(deleted)
        try book.delete(gone)
        let alone = try book.addRecipe(named: "Alone", kind: .make)
        let snapshot = try book.snapshot()

        #expect(snapshot.recipes(of: comte) == [aligot, fondue, tart])
        #expect(snapshot.recipes(of: brie) == [fondue])
        #expect(snapshot.cheeses(of: fondue) == [brie, comte])
        #expect(snapshot.cheeses(of: tart) == [comte])
        #expect(snapshot.cheeses(of: alone) == [])
    }

    // MARK: Default pictures

    @Test func aDefaultPictureIsFoundWhereverInTheGalleryItIs() throws {
        let own = book.addCheese(named: "Own")
        let ownPhoto = try testBook.addPhoto(to: .cheese(own))
        _ = try testBook.addPhoto(to: .cheese(own))
        try book.setDefaultPhoto(ownPhoto, of: own)
        let tasted = book.addCheese(named: "Tasted")
        let tastingPhoto = try testBook.addPhoto(to: .tasting(try testBook.addTasting(to: tasted)))
        try book.setDefaultPhoto(tastingPhoto, of: tasted)
        let made = book.addCheese(named: "Made")
        let entry = try testBook.addJournalEntry(to: try testBook.addBatch(to: made))
        let entryPhoto = try testBook.addPhoto(to: .journalEntry(entry))
        try book.setDefaultPhoto(entryPhoto, of: made)
        let plain = book.addCheese(named: "Plain")
        let plainPhoto = try testBook.addPhoto(to: .cheese(plain))

        let snapshot = try book.snapshot()
        #expect(
            [own, tasted, made, plain].map { snapshot.pagePhotos(of: $0).defaultPhoto }
                == [ownPhoto, tastingPhoto, entryPhoto, plainPhoto])
    }

    /// A default is held as an identifier, so it can name a photo that has since gone,
    /// moved to another page, or been removed.
    @Test func aDefaultThatNamesNoPhotoOfThePagesGalleryReadsAsNone() throws {
        let comte = book.addCheese(named: "Comté")
        let brie = book.addCheese(named: "Brie")
        let ofBrie = try testBook.addPhoto(to: .cheese(brie))
        let recipe = try testBook.addRecipe(named: "Fondue", kind: .dish, for: comte)
        let ofRecipe = try testBook.addPhoto(to: .recipe(recipe))

        for stray in [ofBrie.recordIdentifier, ofRecipe.recordIdentifier, UUID()] {
            comte.defaultPhotoIdentifier = stray
            #expect(try book.snapshot().pagePhotos(of: comte).defaultPhoto == nil)
        }
        // Two pages naming one photo: only the page whose gallery holds it shows it.
        brie.defaultPhotoIdentifier = ofBrie.recordIdentifier
        comte.defaultPhotoIdentifier = ofBrie.recordIdentifier
        let snapshot = try book.snapshot()
        #expect([comte, brie].map { snapshot.pagePhotos(of: $0).defaultPhoto } == [nil, ofBrie])

        let moving = try testBook.addPhoto(to: .cheese(comte))
        try book.setDefaultPhoto(moving, of: comte)
        #expect(try book.snapshot().pagePhotos(of: comte).defaultPhoto === moving)
        try book.delete(moving)
        #expect(try book.snapshot().pagePhotos(of: comte).defaultPhoto == nil)
    }

    @Test func aStarterPhotoThatWasRemovedOrSetAsideIsNoDefault() throws {
        let comte = testBook.insert(try Cheese(starterKey: try StarterKey("cheese.comte"), name: "Comté"))
        for (key, action) in [("photo.comte-1", RemovalAction.remove), ("photo.comte-2", .unknown("archive"))] {
            let photo = testBook.insert(try Photo(starterKey: try StarterKey(key)))
            photo.assign(to: .cheese(comte))
            try book.setDefaultPhoto(photo, of: comte)
            #expect(try book.snapshot().pagePhotos(of: comte).defaultPhoto === photo)
            testBook.insert(Removal(target: photo.removalTarget, action: action))
            #expect(try book.snapshot().pagePhotos(of: comte).defaultPhoto == nil)
        }
    }

    @Test func aRecipesDefaultPictureIsOneOfItsOwnPhotos() throws {
        let recipe = try book.addRecipe(named: "Fondue", kind: .dish)
        #expect(try book.snapshot().pagePhotos(of: recipe).defaultPhoto == nil)
        let photo = try testBook.addPhoto(to: .recipe(recipe))
        try book.setDefaultPhoto(photo, of: recipe)
        #expect(try book.snapshot().pagePhotos(of: recipe).defaultPhoto === photo)
        recipe.defaultPhotoIdentifier = UUID()
        #expect(try book.snapshot().pagePhotos(of: recipe).defaultPhoto === photo)
    }

    @Test func aRecipesDefaultIsOnlyAPhotoItsOwnGalleryShows() throws {
        let fondue = try book.addRecipe(named: "Fondue", kind: .dish)
        let raclette = try book.addRecipe(named: "Raclette", kind: .dish)
        let ofRaclette = try testBook.addPhoto(to: .recipe(raclette))
        #expect(throws: BookError.photoNotInGallery) { try book.setDefaultPhoto(ofRaclette, of: fondue) }

        let photo = try testBook.addPhoto(to: .recipe(fondue))
        let other = try testBook.addPhoto(to: .recipe(fondue))
        try book.setDefaultPhoto(photo, of: fondue)
        #expect(try book.snapshot().pagePhotos(of: fondue).defaultPhoto === photo)
        #expect(Set(try book.snapshot().gallery(of: fondue).map(\.recordIdentifier))
            == [photo.recordIdentifier, other.recordIdentifier])
        testBook.setAside(photo.removalTarget)
        #expect(try book.snapshot().pagePhotos(of: fondue).defaultPhoto === other)
        #expect(try book.snapshot().gallery(of: fondue) == [other])
    }

    // MARK: What a page lists

    @Test func aBatchShowsTheRecipeItFollowedOnlyWhileTheRecipeIsInTheBook() throws {
        let cheese = book.addCheese()
        let make = try book.addRecipe(named: "Tomme", kind: .make)
        let batch = try testBook.addBatch(to: cheese, following: make)
        let plain = try testBook.addBatch(to: cheese)
        #expect(try book.snapshot().recipe(followedBy: batch) === make)
        #expect(try book.snapshot().recipe(followedBy: plain) == nil)

        try book.delete(make, at: moment(100))
        #expect(try book.snapshot().recipe(followedBy: batch) == nil)
        try book.restore(make, at: moment(200))
        #expect(try book.snapshot().recipe(followedBy: batch) === make)
        testBook.setAside(make.removalTarget, at: moment(300))
        #expect(try book.snapshot().recipe(followedBy: batch) == nil)
    }

    @Test func tastingsAndBatchesAreListedNewestFirstAndAJournalFromItsFirstDay() throws {
        let cheese = book.addCheese()
        let days = try ["2026-10-02", "2026-10-03", "2026-10-01"].map(day)
        let tastings = try days.map { try book.addTasting(to: cheese, on: $0) }
        let batches = try days.map { try book.addBatch(to: cheese, madeOn: $0) }
        let entries = try days.map { try book.addJournalEntry(to: batches[0], on: $0) }
        let snapshot = try book.snapshot()
        #expect(snapshot.tastings(of: cheese) == [tastings[1], tastings[0], tastings[2]])
        #expect(snapshot.batches(of: cheese) == [batches[1], batches[0], batches[2]])
        #expect(snapshot.journalEntries(of: batches[0]) == [entries[2], entries[0], entries[1]])
        #expect(snapshot.journalEntries(of: batches[1]) == [])
    }

    // MARK: The summary rating

    private func tasting(of cheese: Cheese, rated stars: Int?) throws -> Tasting {
        let tasting = try book.addTasting(to: cheese)
        tasting.rating = try stars.map { try #require(StarRating(rawValue: $0)) }
        return tasting
    }

    @Test(arguments: [
        ([1], 2), ([5, 5], 10), ([3, 4], 7), ([2, 3], 5), ([3, 3, 4], 7), ([3, 4, 4], 7),
        ([3, 3, 3, 4], 7), ([4, 4, 4, 3], 8), ([3, 3, 3, 3, 4], 6), ([4, 4, 4, 4, 3], 8),
        ([1, 5, 5], 7), ([1, 1, 1, 1, 1, 1, 2], 2),
    ])
    func aPagesRatingIsTheMeanOfItsTastingsToTheHalfStar(stars: [Int], halfStars: Int) throws {
        let cheese = book.addCheese()
        for rating in stars { _ = try tasting(of: cheese, rated: rating) }
        let average = try #require(try book.snapshot().averageRating(of: cheese))
        #expect(average.halfStars == halfStars)
        #expect(average.stars == Double(halfStars) / 2)
    }

    @Test func aPageWithNoRatedTastingHasNoRating() throws {
        let bare = book.addCheese(named: "Brie")
        let unrated = book.addCheese(named: "Comté")
        _ = try tasting(of: unrated, rated: nil)
        let snapshot = try book.snapshot()
        #expect(snapshot.averageRating(of: bare) == nil)
        #expect(snapshot.averageRating(of: unrated) == nil)
    }

    @Test func onlyTheRatedTastingsThePageListsAreAveraged() throws {
        let cheese = book.addCheese(named: "Comté")
        let other = book.addCheese(named: "Brie")
        _ = try tasting(of: cheese, rated: 5)
        _ = try tasting(of: cheese, rated: nil)
        _ = try tasting(of: other, rated: 1)
        let destroyed = try tasting(of: cheese, rated: 1)
        try book.delete(destroyed)

        #expect(try book.snapshot().averageRating(of: cheese)?.halfStars == 10)
    }

    @Test func theLogsOfOneDayKeepTheOrderTheyWereMadeIn() throws {
        let cheese = book.addCheese()
        let batch = try book.addBatch(to: cheese, madeOn: day("2026-10-01"))
        let today = try day("2026-10-03")
        for seconds in [300.0, 100, 400, 200] {
            testBook.insert(Tasting(day: today, createdDate: moment(seconds))).cheese = cheese
            testBook.insert(Batch(madeOn: today, createdDate: moment(seconds))).cheese = cheese
            testBook.insert(JournalEntry(day: today, createdDate: moment(seconds))).batch = batch
        }
        let snapshot = try book.snapshot()
        let oldestFirst = [100.0, 200, 300, 400].map(moment)
        #expect(snapshot.tastings(of: cheese).map(\.createdDate) == oldestFirst.reversed())
        #expect(snapshot.batches(of: cheese).dropLast().map(\.createdDate) == oldestFirst.reversed())
        #expect(snapshot.journalEntries(of: batch).map(\.createdDate) == oldestFirst)
    }

    @Test func ofTwoLogsMadeAtOneMomentTheOrderIsTheSameEachTime() throws {
        let cheese = book.addCheese()
        let today = try day("2026-10-03")
        let same = (0..<6).map { _ in
            testBook.insert(Tasting(day: today, createdDate: moment(500)))
        }
        for tasting in same { tasting.cheese = cheese }
        let expected = same.sorted { $0.recordIdentifier < $1.recordIdentifier }
        #expect(try book.snapshot().tastings(of: cheese) == expected)
    }

    @Test func aTastingAndAJournalEntryShowTheirPhotosLessAnyThatIsHidden() throws {
        let cheese = book.addCheese()
        let tasting = try testBook.addTasting(to: cheese)
        let entry = try testBook.addJournalEntry(to: try testBook.addBatch(to: cheese))
        let ofTasting = try testBook.addPhoto(to: .tasting(tasting))
        let ofEntry = try testBook.addPhoto(to: .journalEntry(entry))
        let hidden = [try testBook.addPhoto(to: .tasting(tasting)), try testBook.addPhoto(to: .journalEntry(entry))]
        hidden.forEach { testBook.setAside($0.removalTarget) }
        testBook.insert(Photo(recordIdentifier: UnsetValue.identifier)).assign(to: .tasting(tasting))
        testBook.insert(Photo(createdDate: UnsetValue.date)).assign(to: .journalEntry(entry))

        let snapshot = try book.snapshot()
        #expect(snapshot.photos(of: tasting) == [ofTasting])
        #expect(snapshot.photos(of: entry) == [ofEntry])
        #expect(Set(snapshot.gallery(of: cheese).map(\.recordIdentifier))
            == [ofTasting.recordIdentifier, ofEntry.recordIdentifier])
    }
}
