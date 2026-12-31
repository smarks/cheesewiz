import CheeseWizCore
import Foundation
import Observation
import SwiftData

/// The open book: what is in it, the place the reader is at, and every change they make.
/// The screens read it from here and change it only through here.
@MainActor
@Observable
final class OpenBook {
    /// The book as it was last read, with what screens have made of it.
    private(set) var reading: BookReading
    /// The book as it was last read: after a change that was whole, when a field was left, or
    /// for a photo that has come. While a name is being typed it stands still otherwise, and
    /// so do the page numbers.
    var snapshot: BookSnapshot { reading.snapshot }
    /// Whether something was saved since the book was read, by a pause in the typing or as a
    /// photo that came in the middle of it.
    @ObservationIgnored private var isSnapshotBehind = false
    /// Whether the next pause in the typing is to show a photo.
    @ObservationIgnored private var hasPhotoToShow = false
    private(set) var place: Place
    /// The screens opened on top of the place, the one in view last. Going back takes
    /// one off; turning to a page, to Contents or to Home closes them all, and Back from there
    /// opens them again.
    var screens: [Screen] = [] {
        didSet {
            guard screens.count < oldValue.count else { return }
            saveEdits()
            textUndos.forget(above: screens.count)
        }
    }
    /// Where the reader was before this place, the latest last. With `screens` it is all that
    /// Back goes by. It is empty on Home, which is the front of the book.
    private var stops: [Stop] = []
    /// The page last turned to, which Contents marks and which Home leads on to. After a
    /// launch it is the page last read before. Nil when none was read yet.
    private(set) var lastPage: Cheese?
    var contents = ContentsArrangement()
    /// A heading of Contents to open at, until Contents has gone to it.
    var headingToOpenAt: ContentsHeading?
    /// The stars pressed on Home since it was opened.
    var homeStars = HomeStars()
    /// A tasting whose notes are to have the cursor, until its screen has seen to it.
    var tastingAwaitingNotes: UUID?
    /// A page just made, until a field on it has the cursor or the reader leaves it.
    private(set) var cheeseAwaitingName: Cheese?
    /// Puts in the book what is being typed on a screen that does not do so letter by
    /// letter, as a name that another value may have.
    @ObservationIgnored var takeTypedName: (() -> Void)?
    /// What stands in a page's tags field and is not a tag yet.
    var typedTag: TypedTag?
    /// What Undo beside a field can put back.
    var textUndos = TextUndos()
    /// What has gone wrong and is not yet dealt with, one of each kind.
    private(set) var troubles: [Trouble] = []

    let kinds: AttributeKinds
    /// The photos being added, whichever page the reader is on meanwhile.
    let photoImports = PhotoImports()
    /// The photos being exported, from whichever gallery.
    let photoExports: PhotoExports
    /// The full-size images, for the viewer and for export only.
    let photoOriginals: PhotoOriginals

    @ObservationIgnored private let book: Book
    @ObservationIgnored private let lastPageRead: LastPageRead
    @ObservationIgnored let starterContent: (() throws -> StarterContent)?
    @ObservationIgnored private let read: (Book) throws -> BookSnapshot
    @ObservationIgnored private let save: (Book) throws -> Void

    /// `starterContent` is nil for a book that is to stay without the starter cheeses,
    /// and `read` and `save` are parameters so that a test can make them fail.
    init(
        container: ModelContainer,
        lastPageRead: LastPageRead,
        starterContent: (() throws -> StarterContent)? = nil,
        exportFolder: URL = PhotoExports.folder,
        read: @escaping (Book) throws -> BookSnapshot = { try $0.snapshot() },
        save: @escaping (Book) throws -> Void = { try $0.save() }
    ) throws {
        book = Book(container: container)
        photoOriginals = PhotoOriginals(container: container)
        photoExports = PhotoExports(of: photoOriginals, folder: exportFolder)
        self.lastPageRead = lastPageRead
        self.starterContent = starterContent
        self.read = read
        self.save = save
        kinds = try AttributeKinds.bundled()
        reading = BookReading(of: try read(book))
        place = .home
        addNewStarterCheeses()
        lastPage = snapshot.page(lastRead: lastPageRead.identifier)
    }

    // MARK: Moving about

    func turn(to cheese: Cheese) { go(to: .page(cheese)) }

    /// The page is the one the arrow stood for when it was pressed, even if saving a name
    /// typed just before moves this page elsewhere in the order. Turning is no step on the way
    /// back: after ten pages, Back still leads to where the first was opened from.
    func turnPage(_ direction: PageDirection) {
        guard case .page(let cheese) = pageTurn(direction) else { return }
        saveEdits()
        show(.page(cheese))
    }

    func openHome() {
        saveEdits()
        stops = []
        show(.home)
    }

    func openContents() { go(to: .contents) }

    /// Goes to another place, and has Back lead to this one, with the screens open on it.
    private func go(to place: Place) {
        saveEdits()
        stops.append(
            Stop(
                place: self.place, screens: screens,
                arrangement: self.place == .contents ? contents : nil
            )
        )
        show(place)
    }

    private func show(_ place: Place, under screens: [Screen] = []) {
        self.screens = screens
        self.place = place
        cheeseAwaitingName = nil
        textUndos = TextUndos()
        homeStars = HomeStars()
        if case .page(let cheese) = place {
            lastPage = cheese
            lastPageRead.identifier = cheese.recordIdentifier
        }
    }

    /// Closes the screen in view, or goes to where the reader was before this place.
    func goBack() {
        guard screens.isEmpty else {
            screens.removeLast()
            return
        }
        saveEdits()
        guard let index = indexOfStopBefore else { return }
        let stop = stops[index]
        stops.removeSubrange(index...)
        show(stop.place, under: stop.screens)
        if let arrangement = stop.arrangement { contents = arrangement }
    }

    /// What Back leads to from the place. Nil on Home, which has no Back.
    var wayBack: WayBack? {
        indexOfStopBefore.map { WayBack(name: stops[$0].title, go: goBack) }
    }

    /// What Back leads to from a screen open on the place.
    func wayBack(from screen: Screen) -> WayBack {
        // One just closed is no longer among them, and slides away from over the last.
        let under = Array(screens.prefix { $0 != screen })
        return WayBack(name: Stop(place: place, screens: under).title) { [weak self] in
            // It can be pressed again while it slides away, and what is under it stays.
            if let self, screens.last == screen { goBack() }
        }
    }

    /// The last stop that is not this place itself, to which the arrows can lead round.
    private var indexOfStopBefore: Int? {
        stops.lastIndex { $0.place != place || !$0.screens.isEmpty }
    }

    func open(_ screen: Screen) {
        saveEdits()
        screens.append(screen)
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

    // MARK: Changing the book

    /// Makes a change that is whole at once, such as a tick, a new tasting or a
    /// deletion, then saves it and reads the book again. Nil if the book refused it,
    /// which a row on the page then says. Typing does not come here: it goes to the
    /// record letter by letter, and is saved when it pauses and when its field is left.
    @discardableResult
    func change<Result>(_ work: (Book) throws -> Result) -> Result? {
        saveRecords()
        do {
            let result = try work(book)
            settle()
            return result
        } catch {
            report(.changing, error)
            return nil
        }
    }

    /// Adds a photo, which can come at any moment, without a word of what is being typed
    /// being saved by it. It shows at once, or at the next pause if it came between two
    /// letters. A name that is half typed takes its place in the order then.
    func add(_ photo: ImportedPhoto, to owner: PhotoOwner) throws {
        // The page itself may be among what could not be saved.
        if let trouble = troubles.first(where: { $0.kind == .saving }) { throw trouble.error }
        try book.addPhotoApart(photo, to: owner, saving: save)
        if hasUnsavedEdits {
            isSnapshotBehind = true
            hasPhotoToShow = true
        } else {
            readAgain()
        }
    }

    func requirePlace(for owner: PhotoOwner) throws {
        try book.requirePlace(for: owner)
    }

    func addCheese() {
        saveEdits()
        let cheese = book.addCheese()
        settle()
        go(to: .page(cheese))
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

    /// Called for every letter typed. The record changes at once; the new page order comes
    /// with `saveEdits`, when the typing is over.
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
        guard change({ try $0.delete(cheese) }) != nil else { return }
        if let neighbor {
            show(.page(neighbor))
        } else {
            show(.contents)
            lastPage = nil
            lastPageRead.identifier = nil
        }
    }

    /// Deletes a batch for good. Its screen goes first, also from the way back: a record that
    /// is gone cannot be read.
    func delete(_ batch: Batch) {
        screens.removeAll { $0 == .batch(batch) }
        for index in stops.indices { stops[index].screens.removeAll { $0 == .batch(batch) } }
        change { try $0.delete(batch) }
    }

    // MARK: Saving

    /// Saves what was typed, and makes a tag of what stands in the tags field. Called when
    /// the reader goes on: to another field, another page or another screen, or out of the
    /// app.
    func saveEdits() {
        addTagLeftInField()
        saveRecords()
    }

    /// Saves what was typed into the records, reads the book again with it, and leaves a tag
    /// that is still being typed in its field. Called when no more than the typing ends: the
    /// keyboard is put away, or another app is in front for a while. What a pause has saved
    /// already is still to be read.
    func saveRecords() {
        // Out of the way while it works, since the change it makes comes back here.
        let take = takeTypedName
        takeTypedName = nil
        take?()
        takeTypedName = take
        if hasUnsavedEdits || isSnapshotBehind { settle() }
    }

    /// Saves what was typed so far, for a pause in the typing. Reading the whole book takes
    /// long enough to hold up the next letter, and would put a name that is half typed in
    /// its place in the order, so that is left to `saveRecords`, unless a photo has come
    /// meanwhile. One that did not show would be taken for lost.
    func saveAtPause() {
        guard hasUnsavedEdits else { return }
        isSnapshotBehind = true
        attempt(.saving) { try save(book) }
        if hasPhotoToShow { readAgain() }
    }

    var hasUnsavedEdits: Bool { book.hasUnsavedChanges }

    /// Where the book is kept on this device; nil for one in memory only.
    var files: BookFiles? { book.files }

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
        readAgain()
    }

    private func readAgain() {
        attempt(.reading) {
            reading = BookReading(of: try read(book))
            isSnapshotBehind = false
            hasPhotoToShow = false
            stops = stops.compactMap { $0.remaining(in: snapshot) }
        }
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
    /// The front of the book, which the app opens on.
    case home
    case page(Cheese)
    case contents
}
