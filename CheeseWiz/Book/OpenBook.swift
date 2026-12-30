import CheeseWizCore
import Foundation
import Observation
import SwiftData

/// The open book: what is in it, the place the reader is at, and every change they make.
/// The screens read it from here and change it only through here.
@MainActor
@Observable
final class OpenBook {
    /// The book as of the last saved change. While a name is being typed it stands still,
    /// and so do the page numbers.
    private(set) var snapshot: BookSnapshot
    private(set) var place: Place
    /// The page last turned to, which Contents marks and leads back to.
    private(set) var lastPage: Cheese?
    /// A page just made, until a field on it has the cursor or the reader leaves it.
    private(set) var cheeseAwaitingName: Cheese?
    /// What has gone wrong and is not yet dealt with, one of each kind.
    private(set) var troubles: [Trouble] = []

    let kinds: AttributeKinds

    @ObservationIgnored private let book: Book
    @ObservationIgnored private let lastPageRead: LastPageRead
    @ObservationIgnored private let starterContent: (() throws -> StarterContent)?
    @ObservationIgnored private let read: (Book) throws -> BookSnapshot
    @ObservationIgnored private let save: (Book) throws -> Void

    /// `starterContent` is nil for a book that is to stay without the starter cheeses,
    /// and `read` and `save` are parameters so that a test can make them fail.
    init(
        container: ModelContainer,
        lastPageRead: LastPageRead,
        starterContent: (() throws -> StarterContent)? = nil,
        read: @escaping (Book) throws -> BookSnapshot = { try $0.snapshot() },
        save: @escaping (Book) throws -> Void = { try $0.save() }
    ) throws {
        book = Book(container: container)
        self.lastPageRead = lastPageRead
        self.starterContent = starterContent
        self.read = read
        self.save = save
        kinds = try AttributeKinds.bundled()
        snapshot = try read(book)
        place = .contents
        addNewStarterCheeses()
        switch snapshot.opening(lastRead: lastPageRead.identifier) {
        case .page(let cheese):
            place = .page(cheese)
            lastPage = cheese
        case .contents:
            break
        }
    }

    // MARK: Moving about

    func turn(to cheese: Cheese) {
        saveEdits()
        open(cheese)
    }

    /// The page is the one the arrow stood for when it was pressed, even if saving a name
    /// typed just before moves this page elsewhere in the order.
    func turnPage(_ direction: PageDirection) {
        if case .page(let cheese) = pageTurn(direction) { turn(to: cheese) }
    }

    func openContents() {
        saveEdits()
        place = .contents
        cheeseAwaitingName = nil
    }

    func returnToLastPage() {
        if let lastPage { turn(to: lastPage) }
    }

    /// What turning the page one way would do from here.
    func pageTurn(_ direction: PageDirection) -> PageTurn {
        guard case .page(let cheese) = place else { return .blocked(.noPageOpen) }
        guard snapshot.pageNumber(of: cheese) != nil else { return .blocked(.notNumbered) }
        let neighbor =
            switch direction {
            case .previous: snapshot.page(before: cheese)
            case .next: snapshot.page(after: cheese)
            }
        if let neighbor { return .page(neighbor) }
        if snapshot.cheeses.count == 1 { return .blocked(.onlyPage) }
        return .blocked(direction == .previous ? .firstPage : .lastPage)
    }

    private func open(_ cheese: Cheese) {
        place = .page(cheese)
        lastPage = cheese
        lastPageRead.identifier = cheese.recordIdentifier
        cheeseAwaitingName = nil
    }

    // MARK: Changing the book

    func addCheese() {
        let cheese = book.addCheese()
        settle()
        open(cheese)
        cheeseAwaitingName = cheese
    }

    /// Adds the starter cheeses the book has not been given yet: all of them the first
    /// time, and later those that a new version of the app brings. The book remembers what
    /// it was given, so one the reader has deleted does not come back.
    private func addNewStarterCheeses() {
        guard let starterContent else { return }
        attempt(.seeding) { try book.seed(starterContent()) }
        saveEdits()
    }

    func fieldTookCursor() {
        cheeseAwaitingName = nil
    }

    /// Called for every letter typed. The record changes at once; the save and the new
    /// page order come with `saveEdits`, when the typing is over.
    func rename(_ cheese: Cheese, to name: String) {
        cheese.rename(to: name)
    }

    func changeAbout(_ cheese: Cheese, to about: String) {
        cheese.changeAbout(to: about)
    }

    /// Moves a page to Deleted and turns to the page that takes its place: the next, the
    /// previous when it was the last, and Contents when it was the only one.
    func delete(_ cheese: Cheese) {
        saveEdits()
        let neighbor = snapshot.page(after: cheese) ?? snapshot.page(before: cheese)
        do {
            try book.delete(cheese)
        } catch {
            report(.changing, error)
            return
        }
        settle()
        if let neighbor {
            open(neighbor)
        } else {
            place = .contents
            lastPage = nil
            lastPageRead.identifier = nil
        }
    }

    // MARK: Saving

    /// Saves what was typed. Called when a field is left, before the page is, and when the
    /// reader leaves the app, closes its window or quits it.
    func saveEdits() {
        if hasUnsavedEdits { settle() }
    }

    var hasUnsavedEdits: Bool { book.hasUnsavedChanges }

    func dealWith(_ trouble: Trouble) {
        troubles.removeAll { $0.kind == trouble.kind }
        switch trouble.kind {
        case .saving, .reading: settle()
        case .seeding: addNewStarterCheeses()
        case .changing: break
        }
    }

    /// Saves, and reads the book again. The book is read even if the save failed: the
    /// change is still in it, and the page says that it is not saved.
    private func settle() {
        attempt(.saving) { try save(book) }
        attempt(.reading) { snapshot = try read(book) }
    }

    private func attempt(_ kind: Trouble.Kind, _ work: () throws -> Void) {
        do {
            try work()
            troubles.removeAll { $0.kind == kind }
        } catch {
            report(kind, error)
        }
    }

    private func report(_ kind: Trouble.Kind, _ error: any Error) {
        if let standing = troubles.firstIndex(where: { $0.kind == kind }) {
            troubles[standing].error = error
        } else {
            troubles.append(Trouble(kind: kind, error: error))
        }
    }
}

/// Where the reader is in the book.
enum Place: Equatable {
    case page(Cheese)
    case contents
}
