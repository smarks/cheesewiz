import CheeseWizCore
import Foundation
import Testing

@testable import CheeseWiz

@MainActor
struct OpenBookTests {
    // MARK: Opening

    @Test(arguments: [[], ["Comté", "Brie"]])
    func aFirstLaunchOpensOnHomeWithNoPageToGoOnTo(names: [String]) throws {
        let test = try TestOpenBook(opensAtPage: false)
        for name in names { test.book.change { $0.addCheese(named: name) } }
        let reopened = try test.reopened()
        #expect(reopened.snapshot.cheeses.count == names.count)
        #expect(reopened.place == .home)
        #expect(reopened.lastPage == nil)
        reopened.returnToLastPage()
        #expect(reopened.place == .home)
    }

    @Test func theBookReopensOnHomeWhichLeadsToThePageLastRead() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté", "Edam")
        test.book.turnPage(.next)
        test.book.openContents()
        test.book.openHome()
        let reopened = try test.reopened()
        #expect(reopened.place == .home)
        #expect(reopened.lastPage?.name == "Comté")
        reopened.returnToLastPage()
        #expect(reopened.openName == "Comté")
    }

    @Test func aPageLastReadThatWasDeletedIsNotGoneOnTo() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        try test.records.delete(#require(test.records.snapshot().cheeses.first))
        try test.records.save()
        let reopened = try test.reopened()
        #expect(reopened.pageIdentifiers.count == 1)
        #expect(reopened.lastPage == nil)
    }

    @Test func goingHomeSavesWhatWasTypedAndClosesTheScreens() throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let brie = try #require(test.book.lastPage)
        test.book.open(.tastings(brie))
        test.book.rename(brie, to: "Feta")
        test.book.openHome()
        #expect(test.book.place == .home)
        #expect(test.book.screens.isEmpty)
        #expect(try test.savedNames() == ["Feta"])
        #expect(test.book.pageTurn(.next) == .blocked(.noPageOpen))

        test.book.addCheese()
        test.book.openHome()
        #expect(test.book.cheeseAwaitingName == nil)
    }

    // MARK: Starter cheeses

    @Test func aNewBookIsFilledSavedAndOpensOnHome() throws {
        let test = try TestOpenBook(starterFile: .init(), opensAtPage: false)
        #expect(test.book.snapshot.cheeses.count == 40)
        #expect(test.book.place == .home)
        #expect(test.book.lastPage == nil)
        #expect(test.book.troubles.isEmpty)
        #expect(try test.saved().count == 40)
    }

    @Test func aFilledBookIsNotFilledAgainAndADeletedCheeseStaysDeleted() throws {
        let test = try TestOpenBook(starterFile: .init())
        let deleted = try #require(test.book.lastPage)
        test.book.delete(deleted)
        let reopened = try test.reopened()
        #expect(reopened.snapshot.cheeses.count == 39)
        #expect(!reopened.pageIdentifiers.contains(deleted.recordIdentifier))
        #expect(try test.saved().count == 40)
    }

    @Test func aBookThatCannotBeFilledOpensAndSaysSoUntilItIsFilled() throws {
        let starterFile = TestOpenBook.StarterFile()
        starterFile.isMissing = true
        let test = try TestOpenBook(cheeses: "Zamorano", starterFile: starterFile)
        #expect(test.book.openName == "Zamorano")
        #expect(test.book.troubles.map(\.kind) == [.seeding])
        #expect(test.book.troubles.first?.error is FileIsMissing)

        test.book.openContents()
        try test.book.dealWith(#require(test.book.troubles.first))
        #expect(test.book.troubles.map(\.kind) == [.seeding])

        starterFile.isMissing = false
        try test.book.dealWith(#require(test.book.troubles.first))
        #expect(test.book.troubles.isEmpty)
        #expect(test.book.snapshot.cheeses.count == 41)
        #expect(try test.saved().count == 41)
        // The reader is left where they were.
        #expect(test.book.place == .contents)
    }

    @Test func starterCheesesThatCannotBeSavedAreShownAndSavedLater() throws {
        let disk = TestOpenBook.Disk()
        disk.isFull = true
        let test = try TestOpenBook(starterFile: .init(), disk: disk)
        #expect(test.book.snapshot.cheeses.count == 40)
        #expect(test.book.troubles.map(\.kind) == [.saving])
        #expect(try test.saved().isEmpty)

        disk.isFull = false
        try test.book.dealWith(#require(test.book.troubles.first))
        #expect(test.book.troubles.isEmpty)
        #expect(try test.saved().count == 40)
    }

    // MARK: Turning pages

    @Test func pagesTurnFromAToZAndStopAtTheEnds() throws {
        let book = try TestOpenBook(cheeses: "Edam", "Brie", "Comté").book
        #expect(book.pageTurn(.previous) == .blocked(.firstPage))
        book.turnPage(.previous)
        #expect(book.openName == "Brie")
        book.turnPage(.next)
        #expect(book.openName == "Comté")
        book.turnPage(.next)
        #expect(book.openName == "Edam")
        #expect(book.pageTurn(.next) == .blocked(.lastPage))
        book.turnPage(.next)
        #expect(book.openName == "Edam")
        book.turnPage(.previous)
        #expect(book.openName == "Comté")
    }

    @Test func aBookOfOnePageSaysSoAtBothArrows() throws {
        let book = try TestOpenBook(cheeses: "Brie").book
        #expect(book.pageTurn(.previous) == .blocked(.onlyPage))
        #expect(book.pageTurn(.next) == .blocked(.onlyPage))
    }

    @Test func noPageTurnsFromContents() throws {
        let book = try TestOpenBook(cheeses: "Brie", "Comté").book
        book.openContents()
        #expect(book.pageTurn(.next) == .blocked(.noPageOpen))
        book.returnToLastPage()
        #expect(book.openName == "Brie")
    }

    // MARK: Typing

    /// The page number does not jump about while a name is being typed.
    @Test func aTypedNameIsSavedAndTakesItsPlaceInTheOrderWhenTheTypingEnds() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté", "Edam")
        let brie = try #require(test.book.lastPage)
        test.book.rename(brie, to: "Feta")
        #expect(test.book.snapshot.pageNumber(of: brie) == 1)
        #expect(try test.savedNames() == ["Brie", "Comté", "Edam"])

        test.book.saveEdits()
        #expect(test.book.snapshot.pageNumber(of: brie) == 3)
        #expect(try test.savedNames() == ["Comté", "Edam", "Feta"])
    }

    /// The arrow opens the page it stood for when it was pressed.
    @Test func turningThePageSavesWhatWasTypedAndGoesWhereTheArrowPointed() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté", "Edam")
        let brie = try #require(test.book.lastPage)
        test.book.rename(brie, to: "Zamorano")
        test.book.changeAbout(brie, to: "Sheep's milk")
        test.book.turnPage(.next)
        #expect(test.book.openName == "Comté")
        #expect(try test.savedNames() == ["Comté", "Edam", "Zamorano"])
        #expect(try test.saved().last?.about == "Sheep's milk")
    }

    @Test(arguments: ["", "   ", "\u{200B}"])
    func aNameThatShowsNothingIsShownAsNotGiven(name: String) throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let cheese = try #require(test.book.lastPage)
        #expect(cheese.displayName == "Brie")
        cheese.rename(to: name)
        #expect(cheese.displayName == "Unnamed cheese")
    }

    // MARK: New cheese and Delete

    @Test func aNewCheeseIsSavedOpenAndWaitingForItsName() throws {
        let test = try TestOpenBook(cheeses: "Brie")
        test.book.addCheese()
        let made = try #require(test.book.cheeseAwaitingName)
        #expect(test.book.place == .page(made))
        #expect(made.name == "")
        #expect(try test.saved().count == 2)
        // Its records cannot be read once it is gone.
        let reopened = try test.reopened()
        #expect(reopened.pageIdentifiers == test.book.pageIdentifiers)
        #expect(reopened.lastPage?.name == "")

        test.book.fieldTookCursor()
        #expect(test.book.cheeseAwaitingName == nil)
    }

    @Test func leavingANewPageForgetsThatItWantedAName() throws {
        let book = try TestOpenBook(cheeses: "Brie").book
        book.addCheese()
        book.turnPage(.previous)
        #expect(book.openName == "Brie")
        #expect(book.cheeseAwaitingName == nil)

        book.addCheese()
        book.openContents()
        #expect(book.cheeseAwaitingName == nil)
    }

    @Test func deletingTurnsToTheNextPageThenThePreviousThenContents() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté", "Edam")
        let book = test.book
        book.turnPage(.next)
        try book.delete(#require(book.lastPage))
        #expect(book.openName == "Edam")
        try book.delete(#require(book.lastPage))
        #expect(book.openName == "Brie")
        try book.delete(#require(book.lastPage))
        #expect(book.place == .contents)
        #expect(book.lastPage == nil)
        #expect(book.snapshot.deletedCheeses.map(\.name) == ["Brie", "Comté", "Edam"])
        #expect(book.troubles.isEmpty)
        #expect(try test.reopened().lastPage == nil)
    }

    // MARK: Trouble

    @Test func aFailedSaveIsReportedUntilASaveWorks() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        test.disk.isFull = true
        test.book.addCheese()
        #expect(test.book.snapshot.cheeses.count == 3)
        #expect(test.book.troubles.map(\.kind) == [.saving])
        #expect(test.book.troubles.first?.error is DiskIsFull)

        // VoiceOver is told once, and again when Try again has failed too.
        let first = test.book.troubles.first?.occurrence
        test.book.turnPage(.next)
        #expect(test.book.troubles.first?.occurrence == first)
        try test.book.dealWith(#require(test.book.troubles.first))
        #expect(test.book.troubles.map(\.kind) == [.saving])
        #expect(test.book.troubles.first?.occurrence != first)
        #expect(try test.saved().count == 2)

        test.disk.isFull = false
        try test.book.dealWith(#require(test.book.troubles.first))
        #expect(test.book.troubles.isEmpty)
        #expect(try test.saved().count == 3)
    }

    /// The arrows of a page with no number are disabled, and the page says why.
    @Test func aNewPageOfABookThatCannotBeReadHasNoNumberUntilItCan() throws {
        let test = try TestOpenBook(cheeses: "Brie")
        test.disk.isUnreadable = true
        test.book.addCheese()
        #expect(test.book.troubles.map(\.kind) == [.reading])
        #expect(test.book.pageTurn(.previous) == .blocked(.notNumbered))
        #expect(test.book.pageTurn(.next) == .blocked(.notNumbered))

        test.disk.isUnreadable = false
        try test.book.dealWith(#require(test.book.troubles.first))
        #expect(test.book.troubles.isEmpty)
        #expect(test.book.pageTurn(.next) == .blocked(.lastPage))
    }

    /// The system's words for an error it does not know name a type and a number.
    @Test(arguments: [
        BookError.emptyName, .notInBook(.removed), .notInBook(.folded), .notInBook(.setAside),
        .notInBook(.notArrived), .notInBook(.destroyed), .notInBook(.anotherContext),
        .notInDeleted, .photoNotInGallery, .notAMakeRecipe, .batchesFollowRecipe(2),
        .notOfOneKind, .kindHasNoPlaces, .placeOutOfRange,
    ])
    func aRefusalIsExplainedInWords(error: BookError) {
        let reason = Trouble(kind: .changing, error: error).reason
        #expect(reason.hasSuffix("."))
        #expect(!reason.contains("Error"))
    }

    @Test func aRefusedChangeIsReportedUntilItIsDismissed() throws {
        let book = try TestOpenBook(cheeses: "Brie", "Comté").book
        let brie = try #require(book.lastPage)
        book.delete(brie)
        book.delete(brie)
        #expect(book.troubles.map(\.kind) == [.changing])
        #expect(book.troubles.first?.error as? BookError == .notInBook(.removed))
        #expect(book.openName == "Comté")

        book.openContents()
        #expect(book.troubles.count == 1)
        try book.dealWith(#require(book.troubles.first))
        #expect(book.troubles.isEmpty)
    }
}

extension OpenBook {
    /// The name on the open page; nil in Contents.
    fileprivate var openName: String? {
        if case .page(let cheese) = place { cheese.name } else { nil }
    }

    /// Two books opened from one store have records of their own, but these are the same.
    var pageIdentifiers: [UUID] { snapshot.cheeses.map(\.recordIdentifier) }
}
