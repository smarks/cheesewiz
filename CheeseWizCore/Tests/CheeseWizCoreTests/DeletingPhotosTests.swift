import Foundation
import Testing

@testable import CheeseWizCore

/// Deleting photos that were chosen together.
struct DeletingPhotosTests {
    private let testBook: TestBook
    private let comte: Cheese
    private var book: Book { testBook.book }

    init() throws {
        testBook = try TestBook()
        comte = testBook.addCheese()
    }

    @Test(arguments: [false, true])
    func oneThatIsGoneAlreadyDoesNotKeepTheOthers(isSaved: Bool) throws {
        let photos = try (1...3).map { _ in try testBook.addPhoto(to: .cheese(comte)) }
        try book.save()
        // In another window.
        try book.delete(photos[1])
        if isSaved { try book.save() }
        try book.delete(photos)
        try book.save()
        #expect(try testBook.saved(Photo.self).isEmpty)
        #expect(try testBook.saved(PhotoOriginal.self).isEmpty)
    }

    @Test func oneThatIsRefusedKeepsThemAll() throws {
        let own = try testBook.addPhoto(to: .cheese(comte))
        let setAside = try testBook.starterPhoto("photo.comte-1", on: comte)
        testBook.insert(Removal(target: setAside.removalTarget, action: .unknown("archive")))
        try book.save()
        #expect(throws: BookError.notInBook(.setAside)) { try book.delete([own, setAside]) }
        #expect(!book.hasUnsavedChanges)
        #expect(try testBook.saved(Photo.self).count == 2)
    }
}
