import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

/// Adding a photo to the book, and which picture a page then shows. What the importer makes
/// of a file is in `Photos/`; here it is made up.
struct PagePhotosTests {
    private let testBook: TestBook
    private var book: Book { testBook.book }

    init() throws {
        testBook = try TestBook()
    }

    private func imported(_ name: String = "rind") -> ImportedPhoto {
        ImportedPhoto(
            original: Data("original of \(name)".utf8),
            thumbnail: Data("thumbnail of \(name)".utf8),
            takenOn: moment(500),
            caption: name,
            credit: "Ada",
            latitude: 46.7,
            longitude: 5.9
        )
    }

    /// Four owners, one of each kind, all on pages of their own.
    private func owners() throws -> (pages: [PhotoOwner], cheeses: [Cheese], recipe: Recipe) {
        let own = book.addCheese(named: "Comté")
        let tasted = book.addCheese(named: "Edam")
        let made = book.addCheese(named: "Tomme")
        let recipe = try book.addRecipe(named: "Fondue", kind: .dish)
        let entry = try book.addJournalEntry(to: try book.addBatch(to: made))
        return (
            [
                .cheese(own), .recipe(recipe), .tasting(try book.addTasting(to: tasted)),
                .journalEntry(entry),
            ],
            [own, tasted, made], recipe
        )
    }

    // MARK: Adding

    @Test func anAddedPhotoIsSavedWithItsOriginalAndAllItsFileCarried() throws {
        let cheese = book.addCheese(named: "Comté")
        try book.addPhoto(imported(), to: .cheese(cheese), at: moment(900))
        try book.save()

        let saved = try testBook.saved(Photo.self)
        let photo = try #require(saved.first)
        #expect(saved.count == 1)
        #expect(photo.cheese?.recordIdentifier == cheese.recordIdentifier)
        #expect(photo.original?.imageData == Data("original of rind".utf8))
        #expect(photo.thumbnail == Data("thumbnail of rind".utf8))
        #expect(photo.takenOn == moment(500))
        #expect(photo.caption == "rind")
        #expect(photo.credit == "Ada")
        #expect(photo.latitude == 46.7)
        #expect(photo.longitude == 5.9)
        #expect(photo.createdDate == moment(900))
    }

    @Test func aPhotoGoesToEachKindOfOwner() throws {
        let (pages, cheeses, recipe) = try owners()
        let photos = try pages.map { try book.addPhoto(imported(), to: $0) }
        let snapshot = try book.snapshot()
        #expect(cheeses.map { snapshot.pagePhotos(of: $0).all } == [[photos[0]], [photos[2]], [photos[3]]])
        #expect(snapshot.pagePhotos(of: recipe).all == [photos[1]])
    }

    @Test func nothingIsAddedToAPageInDeleted() throws {
        let (pages, cheeses, recipe) = try owners()
        for cheese in cheeses { try book.delete(cheese) }
        try book.delete(recipe)
        for owner in pages {
            #expect(throws: BookError.notInBook(.removed)) {
                try book.addPhoto(imported(), to: owner)
            }
        }
        #expect(try testBook.context.fetch(FetchDescriptor<Photo>()).isEmpty)
        #expect(try testBook.context.fetch(FetchDescriptor<PhotoOriginal>()).isEmpty)
    }

    /// As when the page is destroyed while its photos are still being read.
    @Test func nothingIsAddedToAnOwnerThatIsGone() throws {
        let (pages, cheeses, recipe) = try owners()
        try book.save()
        for cheese in cheeses {
            try book.delete(cheese)
            try book.deletePermanently(cheese)
        }
        try book.delete(recipe)
        try book.deletePermanently(recipe)
        try book.save()
        for owner in pages {
            #expect(throws: BookError.notInBook(.anotherContext)) {
                try book.addPhoto(imported(), to: owner)
            }
        }
    }

    // MARK: Adding in a context of its own

    @Test func aPhotoAddedApartIsSavedAndSeenHereOnEachKindOfOwner() throws {
        let (pages, cheeses, recipe) = try owners()
        try book.save()
        for (number, owner) in pages.enumerated() {
            try book.addPhotoApart(imported("\(number)"), to: owner) { try $0.save() }
        }
        #expect(!book.hasUnsavedChanges)
        let snapshot = try book.snapshot()
        #expect(
            cheeses.map { snapshot.pagePhotos(of: $0).all.map(\.caption) } == [["0"], ["2"], ["3"]])
        #expect(snapshot.pagePhotos(of: recipe).all.map(\.caption) == ["1"])
        #expect(
            try Set(testBook.saved(PhotoOriginal.self).map(\.imageData))
                == Set((0...3).map { Data("original of \($0)".utf8) }))
    }

    @Test func aPhotoAddedApartSavesNothingOfWhatIsBeingTyped() throws {
        let (pages, cheeses, recipe) = try owners()
        try book.save()
        for owner in pages {
            switch owner {
            case .cheese(let cheese): cheese.rename(to: "Half")
            case .recipe(let recipe): recipe.rename(to: "Half")
            case .tasting(let tasting): tasting.notes = "Half"
            case .journalEntry(let entry): entry.text = "Half"
            }
            try book.addPhotoApart(imported(), to: owner) { try $0.save() }
        }
        #expect(cheeses[0].name == "Half")
        #expect(book.hasUnsavedChanges)
        #expect(try Set(testBook.saved(Cheese.self).map(\.name)) == ["Comté", "Edam", "Tomme"])
        #expect(try testBook.saved(Recipe.self).map(\.name) == ["Fondue"])
        #expect(try testBook.saved(Tasting.self).map(\.notes) == [""])
        #expect(try testBook.saved(JournalEntry.self).map(\.text) == [""])

        try book.save()
        #expect(try testBook.saved(Recipe.self).map(\.name) == ["Half"])
        #expect(try testBook.saved(Tasting.self).map(\.notes) == ["Half"])
        let snapshot = try book.snapshot()
        #expect(cheeses.map { snapshot.pagePhotos(of: $0).all.count } == [1, 1, 1])
        #expect(snapshot.pagePhotos(of: recipe).all.count == 1)
    }

    @Test func aPhotoAddedApartThatCannotBeSavedLeavesNothingBehind() throws {
        struct DiskIsFull: Error {}
        let cheese = book.addCheese(named: "Brie")
        try book.save()
        #expect(throws: DiskIsFull.self) {
            try book.addPhotoApart(imported(), to: .cheese(cheese)) { _ in throw DiskIsFull() }
        }
        #expect(!book.hasUnsavedChanges)
        #expect(try book.snapshot().pagePhotos(of: cheese).all.isEmpty)
        #expect(try testBook.saved(Photo.self).isEmpty)
    }

    @Test func thereIsNoPlaceForAPhotoOnAPageInDeleted() throws {
        let cheese = book.addCheese(named: "Brie")
        try book.save()
        try book.requirePlace(for: .cheese(cheese))
        try book.delete(cheese)
        #expect(throws: BookError.notInBook(.removed)) {
            try book.requirePlace(for: .cheese(cheese))
        }
        #expect(throws: BookError.notInBook(.removed)) {
            try book.addPhotoApart(imported(), to: .cheese(cheese)) { try $0.save() }
        }
    }

    // MARK: The picture a page shows

    @Test func theFirstPhotoAddedStandsForThePageUntilAnotherIsChosen() throws {
        let cheese = book.addCheese(named: "Comté")
        #expect(try book.snapshot().pagePhotos(of: cheese).defaultPhoto == nil)
        #expect(try book.snapshot().pagePhotos(of: cheese).all == [])
        let photos = try (1...4).map { number in
            try book.addPhoto(
                imported("\(number)"), to: .cheese(cheese), at: moment(Double(number)))
        }
        #expect(try book.snapshot().pagePhotos(of: cheese).defaultPhoto === photos[0])
        #expect(
            try book.snapshot().pagePhotos(of: cheese).all
                == [photos[0], photos[3], photos[2], photos[1]])

        try book.setDefaultPhoto(photos[2], of: cheese)
        #expect(try book.snapshot().pagePhotos(of: cheese).defaultPhoto === photos[2])
        #expect(
            try book.snapshot().pagePhotos(of: cheese).all
                == [photos[2], photos[3], photos[1], photos[0]])
    }

    @Test func aPageWhoseDefaultIsDeletedShowsTheFirstAddedAndWritesNothing() throws {
        let cheese = book.addCheese(named: "Comté")
        let photos = try (1...3).map { number in
            try book.addPhoto(
                imported("\(number)"), to: .cheese(cheese), at: moment(Double(number)))
        }
        try book.setDefaultPhoto(photos[2], of: cheese)
        try book.save()
        let chosen = photos[2].recordIdentifier

        try book.delete(photos[2])
        try book.save()
        #expect(try book.snapshot().pagePhotos(of: cheese).defaultPhoto === photos[0])
        #expect(try book.snapshot().pagePhotos(of: cheese).all == [photos[0], photos[1]])
        #expect(cheese.defaultPhotoIdentifier == chosen)

        try book.delete(photos[0])
        try book.delete(photos[1])
        #expect(try book.snapshot().pagePhotos(of: cheese).defaultPhoto == nil)
    }

    /// A tasting and a journal entry have no picture that stands for them.
    @Test func aRowOfPhotosHasThoseOfItsOwnerInTheOrderOfThePageOrTheLastAddedFirst() throws {
        let (pages, cheeses, _) = try owners()
        let photos = try pages.map { owner in
            try (1...3).map { try book.addPhoto(imported(), to: owner, at: moment(Double($0))) }
        }
        let onCheeseOfTasting = try book.addPhoto(imported(), to: .cheese(cheeses[1]))
        let snapshot = try book.snapshot()
        for (owner, photos) in zip(pages, photos).prefix(2) {
            #expect(snapshot.photosInOrder(of: owner) == [photos[0], photos[2], photos[1]])
        }
        for (owner, photos) in zip(pages, photos).suffix(2) {
            #expect(snapshot.photosInOrder(of: owner) == photos.reversed())
        }
        #expect(!snapshot.photosInOrder(of: pages[2]).contains(onCheeseOfTasting))
    }

    @Test func aRecipeShowsItsFirstPhotoToo() throws {
        let recipe = try book.addRecipe(named: "Fondue", kind: .dish)
        let first = try book.addPhoto(imported(), to: .recipe(recipe), at: moment(1))
        let second = try book.addPhoto(imported(), to: .recipe(recipe), at: moment(2))
        #expect(try book.snapshot().pagePhotos(of: recipe).defaultPhoto === first)
        try book.setDefaultPhoto(second, of: recipe)
        #expect(try book.snapshot().pagePhotos(of: recipe).all == [second, first])
    }
}
