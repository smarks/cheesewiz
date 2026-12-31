import CheeseWizCore
import Foundation
import Testing

@testable import CheeseWiz

/// The stars to press on Home, without drawing them.
@MainActor
struct HomeStarsTests {
    private let familiar = [
        "Cheddar", "Brie de Meaux", "Mozzarella di Bufala Campana", "Parmigiano Reggiano",
        "Gouda", "Feta",
    ]

    // MARK: The one tasting

    @Test func theFirstStarAddsATastingOfTodayAndTheNextOnesChangeIt() throws {
        let book = try TestOpenBook(starterFile: .init(), opensAtPage: false).book
        let brie = try cheese("Brie de Meaux", in: book)
        #expect(try offer(of: brie, in: book).tastingAdded == nil)

        // One and the same for all presses, as when they come faster than the row is drawn.
        let stars = book.starsOnHome(of: brie)
        stars.wrappedValue = .four
        stars.wrappedValue = .two
        let tasting = try #require(book.snapshot.tastings(of: brie).first)
        #expect(book.snapshot.tastings(of: brie).count == 1)
        #expect(tasting.day == .today)
        #expect(tasting.rating == .two)
        #expect(stars.wrappedValue == .two)
        #expect(!book.hasUnsavedEdits, "a star is saved as soon as it is pressed")
        #expect(try offer(of: brie, in: book).tastingAdded == tasting.recordIdentifier)

        // Taken off, they leave the tasting, and it is the one that has the next.
        stars.wrappedValue = nil
        #expect(book.snapshot.tastings(of: brie) == [tasting])
        #expect(tasting.rating == nil)
        #expect(try offer(of: brie, in: book).tastingAdded == tasting.recordIdentifier)
        stars.wrappedValue = .five
        #expect(book.snapshot.tastings(of: brie) == [tasting])
        #expect(tasting.rating == .five)
    }

    /// As VoiceOver can.
    @Test func turnedDownWhenThereAreNoneTheyAddNoTasting() throws {
        let book = try TestOpenBook(cheeses: "Brie").book
        let brie = book.snapshot.cheeses[0]
        book.openHome()
        book.starsOnHome(of: brie).wrappedValue = nil
        #expect(book.snapshot.tastings(of: brie).isEmpty)
        #expect(try offer(of: brie, in: book).tastingAdded == nil)
    }

    @Test func aCheeseTastedBeforeGetsATastingOfItsOwn() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let brie = test.book.snapshot.cheeses[0]
        let earlier = try test.records.addTasting(to: brie, on: .today.advanced(by: -3))
        test.book.openHome()
        test.book.starsOnHome(of: brie).wrappedValue = .three
        #expect(test.book.snapshot.tastings(of: brie).map(\.rating) == [.three, nil])
        #expect(earlier.rating == nil)
    }

    /// Taken off again, the stars leave a tasting that says nothing, which is not to be one of
    /// two when Home is opened anew.
    @Test(arguments: [("", 1), ("With figs", 2)])
    func aBlankTastingOfTodayTakesTheStars(notes: String, count: Int) throws {
        let book = try TestOpenBook(starterFile: .init(), opensAtPage: false).book
        let brie = try cheese("Brie de Meaux", in: book)
        book.starsOnHome(of: brie).wrappedValue = .four
        book.starsOnHome(of: brie).wrappedValue = nil
        let tasting = try #require(book.snapshot.tastings(of: brie).first)
        book.change { _ in tasting.notes = notes }
        book.openHome()
        book.starsOnHome(of: brie).wrappedValue = .three
        #expect(book.snapshot.tastings(of: brie).count == count)
        #expect(tasting.rating == (count == 1 ? .three : nil))
    }

    /// The app stays in memory for days, with Home as it was left.
    @Test(arguments: [false, true])
    func onAnotherDayAStarDoesNotChangeTheTastingOfTheDayBefore(isBackInFront: Bool) throws {
        let book = try TestOpenBook(starterFile: .init(), opensAtPage: false).book
        let brie = try cheese("Brie de Meaux", in: book)
        book.starsOnHome(of: brie).wrappedValue = .four
        let tasting = try #require(book.snapshot.tastings(of: brie).first)
        book.change { _ in tasting.day = .today.advanced(by: -1) }
        book.homeStars.day = .today.advanced(by: -1)
        if isBackInFront { book.openHomeAnewOnAnotherDay() }
        // Without it the row is still there to be pressed.
        let offered = names(of: try book.homeLists.get().offers)
        #expect(offered.contains("Brie de Meaux") != isBackInFront)

        book.starsOnHome(of: brie).wrappedValue = .two
        #expect(book.snapshot.tastings(of: brie).map(\.rating) == [.four])
        #expect(try book.homeLists.get().rated.map(\.cheese.name) == ["Brie de Meaux"])
        #expect(!names(of: try book.homeLists.get().offers).contains("Brie de Meaux"))
    }

    /// The tasting is in the book, but the book could not be read after that.
    @Test func theNextStarChangesATastingTheBookCouldNotShow() throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let brie = test.book.snapshot.cheeses[0]
        test.book.openHome()
        _ = test.book.homeLists
        test.disk.isUnreadable = true
        let stars = test.book.starsOnHome(of: brie)
        stars.wrappedValue = .four
        stars.wrappedValue = .five
        #expect(test.book.troubles.map(\.kind) == [.reading])
        test.disk.isUnreadable = false
        test.book.dealWith(try #require(test.book.troubles.first))
        #expect(test.book.snapshot.tastings(of: brie).map(\.rating) == [.five])
    }

    // MARK: Until Home is opened anew

    @Test func theCheesesOfANewBookStayWhereTheyAreUntilHomeIsOpenedAnew() throws {
        let book = try TestOpenBook(starterFile: .init(), opensAtPage: false).book
        for name in ["Gouda", "Cheddar"] {
            book.starsOnHome(of: try cheese(name, in: book)).wrappedValue = .four
        }
        var lists = try book.homeLists.get()
        #expect(names(of: lists.offers) == familiar)
        #expect(lists.rated.isEmpty)
        #expect(lists.latestTastings.isEmpty)
        #expect(lists.cheeses.rated.count == 2, "the counts have them at once")

        // The screen over Home is not Home left.
        book.open(.tastings(try cheese("Gouda", in: book)))
        book.goBack()
        #expect(names(of: try book.homeLists.get().offers) == familiar)

        book.openContents()
        book.goBack()
        lists = try book.homeLists.get()
        #expect(book.place == .home)
        #expect(lists.rated.map(\.cheese.name) == ["Cheddar", "Gouda"])
        #expect(lists.latestTastings.map(\.cheese.name) == ["Cheddar", "Gouda"])
        #expect(lists.offers.count == 3)
        #expect(lists.offers.allSatisfy { $0.tastingAdded == nil })
    }

    @Test func theHomeButtonOfAScreenOverHomeOpensItAnew() throws {
        let book = try TestOpenBook(cheeses: "Brie", "Comté").book
        let brie = book.snapshot.cheeses[0]
        book.openHome()
        book.starsOnHome(of: brie).wrappedValue = .four
        book.open(.tastings(brie))
        book.openHome()
        #expect(try book.homeLists.get().rated.map(\.cheese.name) == ["Brie"])
        #expect(names(of: try book.homeLists.get().offers) == ["Comté"])
    }

    @Test func amongRatingsNothingMovesWhileACheeseIsRated() throws {
        let book = try FixtureBook.rated.open(atPage: false)
        let before = try book.homeLists.get()
        let offered = ["Camembert de Normandie", "Brillat-Savarin", "Brunost"]
        #expect(names(of: before.offers) == offered)

        // The last of them, which would be the first once its stars are taken off.
        let stars = book.starsOnHome(of: before.offers[2].cheese)
        for rating in [StarRating.five, nil, .one] {
            stars.wrappedValue = rating
            let lists = try book.homeLists.get()
            #expect(names(of: lists.offers) == offered)
            #expect(lists.rated.map(\.cheese.name) == before.rated.map(\.cheese.name))
            #expect(lists.latestTastings.map(\.id) == before.latestTastings.map(\.id))
            #expect(lists.cheeses.notRated.count == (rating == nil ? 24 : 23))
        }
        book.openHome()
        let after = try book.homeLists.get()
        #expect(after.rated.last?.cheese.name == "Brunost")
        #expect(after.latestTastings.first?.cheese.name == "Brunost")
        #expect(names(of: after.offers).first == offered[0])
        #expect(!names(of: after.offers).contains("Brunost"))
    }

    // MARK: What is deleted meanwhile

    /// Also when the disk took nothing of it, or gave nothing back.
    @Test(arguments: [(false, false), (true, false), (false, true)])
    func aTastingDeletedMeanwhileTakesTheStarsWithItAndTheNextStarAddsAnother(
        isFull: Bool, isUnreadable: Bool
    ) throws {
        let test = try TestOpenBook(starterFile: .init(), opensAtPage: false)
        let book = test.book
        let brie = try cheese("Brie de Meaux", in: book)
        let stars = book.starsOnHome(of: brie)
        stars.wrappedValue = .four
        let deleted = try #require(try offer(of: brie, in: book).tastingAdded)
        book.open(.tastings(brie))
        (test.disk.isFull, test.disk.isUnreadable) = (isFull, isUnreadable)
        book.change { try $0.delete(book.snapshot.tastings(of: brie)[0]) }
        book.goBack()
        #expect(stars.wrappedValue == nil)
        // The lists stay as they were last read, and have no record in them that is gone.
        #expect(try offer(of: brie, in: book).tastingAdded == (isUnreadable ? deleted : nil))
        #expect(names(of: try book.homeLists.get().offers) == familiar)

        stars.wrappedValue = .two
        (test.disk.isFull, test.disk.isUnreadable) = (false, false)
        for trouble in book.troubles { book.dealWith(trouble) }
        #expect(book.snapshot.tastings(of: brie).map(\.rating) == [.two])
        #expect(try offer(of: brie, in: book).tastingAdded != deleted)
        #expect(names(of: try book.homeLists.get().offers) == familiar)
    }

    @Test func aCheeseDeletedMeanwhileIsNoLongerOfferedAndTakesNoStars() throws {
        let book = try TestOpenBook(starterFile: .init(), opensAtPage: false).book
        let cheddar = try cheese("Cheddar", in: book)
        let stars = book.starsOnHome(of: cheddar)
        stars.wrappedValue = .four
        // From another device, say, while Home is in view.
        book.change { try $0.delete(cheddar) }
        #expect(names(of: try book.homeLists.get().offers) == Array(familiar.dropFirst()))
        #expect(try book.homeLists.get().cheeses.rated.isEmpty)
        stars.wrappedValue = .five
        #expect(book.snapshot.tastings(of: cheddar).map(\.rating) == [.four])

        // Opened anew, Home fills the place with the first page not among them.
        book.openHome()
        #expect(
            names(of: try book.homeLists.get().offers)
                == familiar.dropFirst() + ["Brillat-Savarin"]
        )
    }

    @Test func aPageDeletedForGoodLeavesNothingOfItOnHome() throws {
        let book = try TestOpenBook(cheeses: "Brie", "Comté", "Edam").book
        let comte = book.snapshot.cheeses[1]
        book.openHome()
        book.starsOnHome(of: comte).wrappedValue = .four
        book.change { records in
            try records.delete(comte)
            try records.deletePermanently(comte)
        }
        #expect(names(of: try book.homeLists.get().offers) == ["Brie", "Edam"])
    }

    // MARK: Its notes

    @Test func addNotesOpensTheTastingsOfTheCheeseAtTheOneTasting() throws {
        let book = try TestOpenBook(cheeses: "Brie").book
        let brie = book.snapshot.cheeses[0]
        book.openHome()
        book.starsOnHome(of: brie).wrappedValue = .four
        let tasting = try #require(try offer(of: brie, in: book).tastingAdded)
        book.openNotes(ofTasting: tasting, of: brie)
        #expect(book.screens == [.tastings(brie)])
        #expect(book.tastingAwaitingNotes == tasting)
        #expect(book.place == .home)
    }

    private func cheese(_ name: String, in book: OpenBook) throws -> Cheese {
        try #require(book.snapshot.cheeses.first { $0.name == name })
    }

    private func offer(of cheese: Cheese, in book: OpenBook) throws -> HomeLists.Offer {
        try #require(try book.homeLists.get().offers.first { $0.cheese == cheese })
    }

    private func names(of offers: [HomeLists.Offer]) -> [String] { offers.map(\.cheese.name) }
}
