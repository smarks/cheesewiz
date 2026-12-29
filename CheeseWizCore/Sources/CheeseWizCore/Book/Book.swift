import Foundation
import SwiftData

/// The book, as the app changes it. Every record is made here, and every link between
/// records, so that the rules about names, duplicates and removals are kept in one place.
///
/// A page that is in Deleted, folded behind another or set aside is out of the book, and
/// nothing here adds to it, links to it or ticks a value on it; the call throws instead.
/// The text of a page is edited on the record itself and is not held to that: its fields
/// are edited in place, a page out of the book has no screen to edit them on, and an edit
/// that arrives from another device has to be taken whatever state the page is in.
///
/// Nothing here saves, and nothing saves behind the book's back: a change is written
/// when the caller asks with `save`, so several made at once are written together.
///
/// The context is kept from the app. A screen that held it could fetch a page out of
/// Deleted or destroy one that stands, past every rule here.
public struct Book {
    let context: ModelContext
    /// A container's main context does not keep the container, and reading it once the
    /// container is gone stops the app. The book keeps it, so that a book is all a
    /// caller has to hold.
    private let container: ModelContainer

    /// The book the app shows and edits, in the container's main context. The book is
    /// written only by `save()`: a save that SwiftData made by itself could fail without
    /// telling anyone, and would write a change the app had not finished.
    @MainActor
    public init(container: ModelContainer) {
        container.mainContext.autosaveEnabled = false
        self.init(context: container.mainContext)
    }

    init(context: ModelContext) {
        self.context = context
        container = context.container
    }

    /// Whether anything has changed since the book was last saved.
    public var hasUnsavedChanges: Bool {
        context.hasChanges
    }

    public func save() throws {
        try context.save()
    }

    /// The book as it stands now.
    public func snapshot() throws -> BookSnapshot {
        try BookSnapshot(in: context)
    }

    // MARK: Pages and logs

    @discardableResult
    public func addCheese(named name: String = "") -> Cheese {
        inserted(Cheese(name: name))
    }

    /// A recipe, on a cheese's Recipes screen or, with no cheese, on its own.
    @discardableResult
    public func addRecipe(
        named name: String = "",
        kind: RecipeKind,
        for cheese: Cheese? = nil
    ) throws -> Recipe {
        if let cheese { try requireInBook(cheese, RemovalLedger(in: context)) }
        let recipe = inserted(Recipe(name: name, kind: kind))
        if let cheese { cheese.recipes = (cheese.recipes ?? []) + [recipe] }
        return recipe
    }

    @discardableResult
    public func addTasting(to cheese: Cheese, on date: Date = .now) throws -> Tasting {
        try requireInBook(cheese, RemovalLedger(in: context))
        let tasting = inserted(Tasting(date: date))
        tasting.cheese = cheese
        return tasting
    }

    @discardableResult
    public func addBatch(to cheese: Cheese, madeOn date: Date = .now) throws -> Batch {
        try requireInBook(cheese, RemovalLedger(in: context))
        let batch = inserted(Batch(madeOn: date))
        batch.cheese = cheese
        return batch
    }

    @discardableResult
    public func addJournalEntry(to batch: Batch, on date: Date = .now) throws -> JournalEntry {
        try requireInBook(pageOf: batch, RemovalLedger(in: context))
        let entry = inserted(JournalEntry(date: date))
        entry.batch = batch
        return entry
    }

    /// Records are inserted before they are linked, the order SwiftData is surest of.
    func inserted<Record: BookRecord>(_ record: Record) -> Record {
        context.insert(record)
        return record
    }

    // MARK: Links

    public func link(_ recipe: Recipe, to cheese: Cheese) throws {
        let ledger = try RemovalLedger(in: context)
        try requireInBook(recipe, ledger)
        try requireInBook(cheese, ledger)
        let linked = cheese.recipes ?? []
        // SwiftData holds a record once in a relationship as things stand, and a link is
        // made once without relying on that.
        guard !linked.contains(where: { $0 === recipe }) else { return }
        cheese.recipes = linked + [recipe]
    }

    /// Takes the recipe off the cheese. The recipe stays in the book.
    public func unlink(_ recipe: Recipe, from cheese: Cheese) throws {
        let ledger = try RemovalLedger(in: context)
        try requireInBook(recipe, ledger)
        try requireInBook(cheese, ledger)
        cheese.recipes = (cheese.recipes ?? []).filter { $0 !== recipe }
    }

    /// Sets, or with nil clears, the recipe a batch followed. Only a make recipe can be
    /// followed; one of a kind this version does not know is let through.
    public func setRecipe(_ recipe: Recipe?, followedBy batch: Batch) throws {
        let ledger = try RemovalLedger(in: context)
        try requireInBook(pageOf: batch, ledger)
        if let recipe { try requireInBook(recipe, ledger) }
        if recipe?.kind == .dish { throw BookError.notAMakeRecipe }
        batch.recipe = recipe
    }

    /// Changes a recipe's kind. A make recipe that batches follow cannot become a dish:
    /// each of those batches would be left following a recipe that makes no cheese.
    public func changeKind(
        of recipe: Recipe,
        to kind: RecipeKind,
        at date: Date = .now
    ) throws {
        try requireHere(recipe)
        // Nothing to change, and so nothing to refuse: a dish that a batch from another
        // device follows is not turned away for staying a dish.
        guard recipe.kind != kind else { return }
        let followers = (recipe.batches ?? []).filter(\.isPresent).count
        guard kind != .dish || followers == 0 else {
            throw BookError.batchesFollowRecipe(followers)
        }
        recipe.changeKind(to: kind, at: date)
    }

    /// Makes a photo that the page's gallery shows its default picture, or with nil
    /// clears it.
    public func setDefaultPhoto(_ photo: Photo?, of cheese: Cheese) throws {
        let ledger = try RemovalLedger(in: context)
        try requireInBook(cheese, ledger)
        if let photo {
            try requireHere(photo)
            guard photo.isInGallery(of: cheese), ledger.shows(photo) else {
                throw BookError.photoNotInGallery
            }
        }
        cheese.defaultPhotoIdentifier = photo?.recordIdentifier
    }

    public func setDefaultPhoto(_ photo: Photo?, of recipe: Recipe) throws {
        let ledger = try RemovalLedger(in: context)
        try requireInBook(recipe, ledger)
        if let photo {
            try requireHere(photo)
            guard photo.isInGallery(of: recipe), ledger.shows(photo) else {
                throw BookError.photoNotInGallery
            }
        }
        recipe.defaultPhotoIdentifier = photo?.recordIdentifier
    }

    // MARK: Attribute values and tags

    /// The value of this kind with this name: the one in the book when the name folds to
    /// a standing value's, with the spelling the book already has, and otherwise a new
    /// one. "Holiday" and "holiday" are one tag.
    public func value(ofKind kind: AttributeKind, named typed: String) throws -> AttributeValue {
        let name = try TypedName(typed)
        let reading = try ValueReading(
            in: context,
            ledger: RemovalLedger(in: context),
            kindKey: kind.key
        )
        let catalog = ValueCatalog(standing: reading.standing, ofKinds: [kind.key])
        if let existing = catalog.value(ofKindKey: kind.key, foldedName: name.folded) {
            return existing
        }
        return inserted(AttributeValue(kindKey: kind.key, name: name.text))
    }

    /// Renames a value or tag, unless another standing value of its kind has that name.
    /// Then nothing is changed, and the other value is given, so that the app can offer
    /// to merge the two.
    public func rename(_ value: AttributeValue, to typed: String) throws -> ValueRename {
        let name = try TypedName(typed)
        let reading = try ValueReading(
            in: context,
            ledger: RemovalLedger(in: context),
            kindKey: value.kindKey
        )
        let keeper = try family(of: value, in: reading)[0]
        let taken = reading.standing.first { $0 !== keeper && $0.foldedName == name.folded }
        if let taken { return .refused(nameBelongsTo: taken) }
        keeper.rename(to: name.text)
        return .renamed
    }

    /// Settings → Lists: merges one value or tag into another of its kind, the one the
    /// reader keeps. The merged value is hidden behind the kept one, which from then on
    /// shows on every page where either showed just before, and on no other. It is the
    /// fold the pass makes of two duplicates, made by hand; nothing is moved and nothing
    /// destroyed.
    ///
    /// A starter value unticked on a starter cheese is recorded as removed there, and
    /// one such record hides the whole merged value on that cheese. Where the other of
    /// the two showed, the record is answered with a restore, so that the page keeps
    /// what it showed. A record of an action this version does not know is not answered:
    /// it goes on hiding the merged value on its cheese until a version that knows it.
    public func merge(
        _ value: AttributeValue,
        into kept: AttributeValue,
        at date: Date = .now
    ) throws {
        guard value.kindKey == kept.kindKey else { throw BookError.notOfOneKind }
        let ledger = try RemovalLedger(in: context)
        let reading = try ValueReading(in: context, ledger: ledger, kindKey: kept.kindKey)
        let keptFamily = try family(of: kept, in: reading)
        let mergedFamily = try family(of: value, in: reading)
        // Already one value: there is nothing to merge, and a mark from a keeper to its
        // own copy would only make a loop.
        guard mergedFamily[0] !== keptFamily[0] else { return }
        let both = keptFamily + mergedFamily
        // Gathered first, each once: two copies of a starter cheese share their tick
        // records, and the removals were read before any answer here was written.
        var answered = Set<RemovalTarget>()
        for cheese in both.flatMap({ $0.cheeses ?? [] }) where cheese.isPresent {
            guard reading.shows(keptFamily, on: cheese) || reading.shows(mergedFamily, on: cheese)
            else { continue }
            answered.formUnion(
                reading.tickTargets(of: both, on: cheese)
                    .filter { ledger.disposition(of: $0) == .removed }
            )
        }
        for target in answered {
            record(.restore, about: target, ledger, at: date)
        }
        mergedFamily[0].mergedIntoIdentifier = keptFamily[0].recordIdentifier
    }

    /// Sets where the map pins a region, or with nil takes the pin away. The place is
    /// kept on the value the book shows, the keeper of the one given. A value of a kind
    /// that is not looked up on the map, a milk or a tag, has no place and is refused.
    public func setPlace(_ place: RegionPlace?, of value: AttributeValue) throws {
        guard try AttributeKinds.bundled().kind(forKey: value.kindKey)?.geocodes == true else {
            throw BookError.kindHasNoPlaces
        }
        let reading = try ValueReading(
            in: context,
            ledger: RemovalLedger(in: context),
            kindKey: value.kindKey
        )
        try family(of: value, in: reading)[0].place = place
    }

    /// Ticks a value or tag on a cheese. The tick is made on the value's keeper, and only
    /// when no copy of the value is ticked there already.
    public func tick(_ value: AttributeValue, on cheese: Cheese, at date: Date = .now) throws {
        let ledger = try RemovalLedger(in: context)
        try requireInBook(cheese, ledger)
        let reading = try ValueReading(in: context, ledger: ledger, kindKey: value.kindKey)
        let family = try family(of: value, in: reading)
        for target in reading.tickTargets(of: family, on: cheese) {
            record(.restore, about: target, ledger, at: date)
        }
        if !reading.isLinked(family, to: cheese) {
            // The keeper is first in its family.
            cheese.attributeValues = (cheese.attributeValues ?? []) + family.prefix(1)
        }
    }

    /// Unticks a value or tag on a cheese: the cheese's tick on the keeper and on every
    /// copy folded into it. For starter content the unticking is recorded too, so that
    /// another copy of the starter cheese cannot bring the tick back. A value the page
    /// does not show is left as it is, and nothing is recorded: there is no tick for the
    /// reader to take off, and a record that hides one, an action of a later version
    /// among them, is not answered.
    public func untick(_ value: AttributeValue, on cheese: Cheese, at date: Date = .now) throws {
        let ledger = try RemovalLedger(in: context)
        try requireInBook(cheese, ledger)
        let reading = try ValueReading(in: context, ledger: ledger, kindKey: value.kindKey)
        let family = try family(of: value, in: reading)
        guard reading.shows(family, on: cheese) else { return }
        cheese.attributeValues = (cheese.attributeValues ?? []).filter { linked in
            !family.contains { $0 === linked }
        }
        for target in reading.tickTargets(of: family, on: cheese) {
            record(.remove, about: target, ledger, at: date)
        }
    }

    /// A value's keeper, first, and the copies folded into it.
    func family(of value: AttributeValue, in reading: ValueReading) throws -> [AttributeValue] {
        try requireHere(value)
        switch reading.state(of: value) {
        case .standing, .folded: return reading.family(containing: value)
        case .removed: throw BookError.notInBook(.removed)
        case .setAside: throw BookError.notInBook(.setAside)
        case nil: throw BookError.notInBook(.notArrived)
        }
    }

    // MARK: Rules every change begins with

    /// Adds a removal or a restore, unless the latest decision already says as much. A
    /// new decision outranks whatever it answers, an action not known here included.
    func record(
        _ action: RemovalAction,
        about target: RemovalTarget,
        _ ledger: RemovalLedger,
        at date: Date
    ) {
        let wanted: RemovalLedger.Disposition = action == .restore ? .inBook : .removed
        guard ledger.disposition(of: target) != wanted else { return }
        let decided = ledger.dateForDecision(about: target, now: date)
        context.insert(Removal(target: target, action: action, createdDate: decided))
    }

    /// What every change asks first of a record it is handed: that it belongs to this
    /// book's context, has not been destroyed there, and has arrived. The context is
    /// asked first, because a record destroyed and saved can no longer be read.
    func requireHere(_ record: some BookRecord) throws {
        guard record.modelContext === context else {
            throw BookError.notInBook(.anotherContext)
        }
        guard !record.isDeleted else { throw BookError.notInBook(.destroyed) }
        guard record.hasArrived else { throw BookError.notInBook(.notArrived) }
    }

    func requireInBook(_ cheese: Cheese, _ ledger: RemovalLedger) throws {
        try requireHere(cheese)
        switch try cheeseStates(around: cheese, ledger).state(of: cheese) {
        case .standing: return
        case .removed: throw BookError.notInBook(.removed)
        case .setAside: throw BookError.notInBook(.setAside)
        case .folded: throw BookError.notInBook(.folded)
        case nil: throw BookError.notInBook(.notArrived)
        }
    }

    func requireInBook(_ recipe: Recipe, _ ledger: RemovalLedger) throws {
        try requireHere(recipe)
        switch ledger.disposition(of: recipe) {
        case .inBook: return
        case .removed: throw BookError.notInBook(.removed)
        case .setAside: throw BookError.notInBook(.setAside)
        case nil: throw BookError.notInBook(.notArrived)
        }
    }

    /// A batch with no cheese yet, as one can arrive from another device, is let through.
    func requireInBook(pageOf batch: Batch, _ ledger: RemovalLedger) throws {
        try requireHere(batch)
        if let cheese = batch.cheese { try requireInBook(cheese, ledger) }
    }

    /// The states of a cheese and of every cheese that bears on its state, which are the
    /// same states a reading of the whole book gives them. Only copies of one starter
    /// cheese fold, so those are read, with any cheese that shares an identifier with
    /// one of them: of two with one identifier only the first created is read, and that
    /// has to come out here as it does in the snapshot.
    func cheeseStates(
        around cheese: Cheese,
        _ ledger: RemovalLedger
    ) throws -> RecordStates<Cheese> {
        var identifiers = [cheese.recordIdentifier]
        if let key = cheese.starterKey {
            let copies = FetchDescriptor<Cheese>(predicate: #Predicate { $0.starterKey == key })
            identifiers = try context.fetch(copies).map(\.recordIdentifier)
        }
        let bearing = FetchDescriptor<Cheese>(
            predicate: #Predicate { identifiers.contains($0.recordIdentifier) }
        )
        return RecordStates(try context.fetch(bearing), ledger: ledger)
    }
}

/// What came of renaming a value.
public enum ValueRename {
    case renamed
    /// Another standing value of the kind has the name already.
    case refused(nameBelongsTo: AttributeValue)
}

public enum BookError: Error, Equatable {
    /// A value or tag needs a name that shows something.
    case emptyName
    /// The record is not in the book, so it cannot be changed, linked or ticked.
    case notInBook(Absence)
    /// Only a page in Deleted can be restored or deleted permanently.
    case notInDeleted
    /// A default picture has to be one of the page's own photos.
    case photoNotInGallery
    /// A batch follows a make recipe, not a dish.
    case notAMakeRecipe
    /// A make recipe cannot become a dish while this many batches follow it.
    case batchesFollowRecipe(Int)
    /// Only two values of one kind can be merged.
    case notOfOneKind
    /// Only a value of a kind the map looks up, such as a region, has a place.
    case kindHasNoPlaces
    /// A place has to be a point on the globe and a square no longer than the way round it.
    case placeOutOfRange
}

/// Why a record is not in the book.
public enum Absence: Sendable {
    /// A page in Deleted, or a value or tag deleted in Settings.
    case removed
    /// A duplicate, hidden behind its keeper.
    case folded
    /// Hidden by something a later version of the app did.
    case setAside
    /// Still arriving from another device.
    case notArrived
    /// Deleted permanently in this context, and not yet saved.
    case destroyed
    /// It belongs to another context than the book's, or to none: a record never put
    /// in a book, or one that was destroyed and saved.
    case anotherContext
}
