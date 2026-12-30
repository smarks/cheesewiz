import Foundation
import Testing

@testable import CheeseWizCore

/// The orders of a gallery. Each photo is told by its caption.
struct PhotoOrderTests {
    private let testBook: TestBook
    private let cheese: Cheese

    init() throws {
        testBook = try TestBook()
        cheese = testBook.addCheese()
    }

    private func add(
        _ caption: String, at seconds: TimeInterval, takenOn: Date? = nil,
        latitude: Double? = nil, place: String? = nil
    ) throws {
        let imported = ImportedPhoto(
            original: Data([1]), thumbnail: Data([1]), takenOn: takenOn, caption: caption,
            credit: nil, latitude: latitude, longitude: latitude
        )
        let photo = try testBook.book.addPhoto(imported, to: .cheese(cheese), at: moment(seconds))
        photo.placeName = place
    }

    private func captions(_ order: PhotoOrder) throws -> [String] {
        order.sorted(try testBook.book.snapshot().gallery(of: cheese)).map(\.caption)
    }

    @Test func namesGoFromAToZAndPhotosWithNoneComeLast() throws {
        try add("wedge", at: 1)
        try add("", at: 2)
        try add("Écorce", at: 3)
        try add("Rind", at: 4)
        try add(" ", at: 5)
        #expect(try captions(.name) == ["Écorce", "Rind", "wedge", " ", ""])
    }

    @Test func datesGoFromTheLatestAndPhotosWithNoneComeLast() throws {
        try add("undated", at: 1)
        try add("old", at: 2, takenOn: moment(-900))
        try add("new", at: 3, takenOn: moment(900))
        try add("undated too", at: 4)
        #expect(try captions(.dateTaken) == ["new", "old", "undated too", "undated"])
    }

    /// The reader's own photos carry coordinates and no name.
    @Test func placesGoByNameThenByLatitudeAndPhotosWithNeitherComeLast() throws {
        try add("nowhere", at: 1)
        try add("south", at: 2, latitude: -33)
        try add("Poligny", at: 3, latitude: 46.8, place: "Poligny")
        try add("north", at: 4, latitude: 60)
        try add("Aubrac", at: 5, place: "Aubrac")
        #expect(try captions(.place) == ["Aubrac", "Poligny", "north", "south", "nowhere"])
    }

    @Test func amongEqualsTheLastAddedComesFirst() throws {
        for number in 1...3 {
            try add("Rind", at: Double(number), takenOn: moment(5), latitude: Double(number) * 0)
        }
        let newestFirst = try testBook.book.snapshot().gallery(of: cheese)
            .sorted { $0.createdDate > $1.createdDate }
        for order in PhotoOrder.allCases {
            #expect(order.sorted(try testBook.book.snapshot().gallery(of: cheese)) == newestFirst)
        }
    }
}
