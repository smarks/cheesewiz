import Foundation
import SwiftData

/// Deleting. A page goes to Deleted by a `Removal` and comes back by another; the page
/// itself is not changed. Deleting permanently is the only thing that destroys a page.
/// Single items, such as a photo or a tasting, are destroyed at once.
extension Book {
    // MARK: Pages

    /// Moves a cheese to Deleted, with everything on it. Its recipes stay in the book.
    public func delete(_ cheese: Cheese, at date: Date = .now) throws {
        let ledger = try RemovalLedger(in: context)
        try requireInBook(cheese, ledger)
        record(.remove, about: cheese.removalTarget, ledger, at: date)
    }

    public func delete(_ recipe: Recipe, at date: Date = .now) throws {
        let ledger = try RemovalLedger(in: context)
        try requireInBook(recipe, ledger)
        record(.remove, about: recipe.removalTarget, ledger, at: date)
    }

    /// Puts a page in Deleted back as it was.
    public func restore(_ cheese: Cheese, at date: Date = .now) throws {
        let ledger = try RemovalLedger(in: context)
        try requireInDeleted(cheese, ledger)
        record(.restore, about: cheese.removalTarget, ledger, at: date)
    }

    public func restore(_ recipe: Recipe, at date: Date = .now) throws {
        let ledger = try RemovalLedger(in: context)
        try requireInDeleted(recipe, ledger)
        record(.restore, about: recipe.removalTarget, ledger, at: date)
    }

    /// Destroys a cheese in Deleted: the page, everything on it, and every copy folded
    /// into it. Its removal is kept, and is what holds a copy that turns up later in
    /// Deleted and out of the book.
    public func deletePermanently(_ cheese: Cheese) throws {
        let ledger = try RemovalLedger(in: context)
        let states = try requireInDeleted(cheese, ledger)
        states.family(containing: cheese).forEach(context.delete)
    }

    public func deletePermanently(_ recipe: Recipe) throws {
        try requireInDeleted(recipe, RemovalLedger(in: context))
        context.delete(recipe)
    }

    /// Destroys the pages that a Deleted list showed: the entries of the snapshot the
    /// reader was looking at when confirming, each with the copies that list counted as
    /// part of it. Only what is still in Deleted goes. A page that has come into Deleted
    /// since, by a removal from another device, was never shown and is kept; so is one
    /// restored since, and one set aside by a later version of the app.
    public func emptyDeleted(listedIn shown: BookSnapshot) throws {
        guard shown.context === context else { throw BookError.notInBook(.anotherContext) }
        let ledger = try RemovalLedger(in: context)
        // A cheese destroyed since the list was made is not fetched, and so has no state.
        // A recipe destroyed since has no context once saved, and until then reads as
        // not there.
        let cheeses = RecordStates(try context.fetch(FetchDescriptor<Cheese>()), ledger: ledger)
        for cheese in shown.deletedCheeses.flatMap(shown.entry(ofDeleted:))
        where cheeses.state(of: cheese) == .removed {
            context.delete(cheese)
        }
        for recipe in shown.deletedRecipes
        where recipe.modelContext === context && ledger.disposition(of: recipe) == .removed {
            context.delete(recipe)
        }
    }

    @discardableResult
    private func requireInDeleted(
        _ cheese: Cheese,
        _ ledger: RemovalLedger
    ) throws -> RecordStates<Cheese> {
        try requireHere(cheese)
        let states = try cheeseStates(around: cheese, ledger)
        guard states.state(of: cheese) == .removed else { throw BookError.notInDeleted }
        return states
    }

    private func requireInDeleted(_ recipe: Recipe, _ ledger: RemovalLedger) throws {
        try requireHere(recipe)
        guard ledger.disposition(of: recipe) == .removed else { throw BookError.notInDeleted }
    }

    // MARK: Values and tags

    /// Deletes a value or tag, with its ticks: the value, every copy folded into it, and
    /// any starter key among them, so that a seeded copy arriving later is hidden too.
    /// The records stay in the store, hidden. Nothing restores a deleted value.
    public func delete(_ value: AttributeValue, at date: Date = .now) throws {
        let ledger = try RemovalLedger(in: context)
        let reading = try ValueReading(in: context, ledger: ledger, kindKey: value.kindKey)
        for target in Set(try family(of: value, in: reading).map(\.removalTarget)) {
            record(.remove, about: target, ledger, at: date)
        }
    }

    // MARK: Single items

    /// Destroys a photo. A starter photo's removal is recorded as well, so that a copy of
    /// it arriving with another copy of the starter set does not show. A photo set aside
    /// by a later version of the app is hidden, and cannot be deleted by itself. It still
    /// goes with the tasting, journal entry or batch it is on when the reader deletes
    /// that, and with its page when the page is deleted permanently: they asked for all
    /// of it to go, and a refusal on account of a photo they cannot see would explain
    /// nothing to them.
    public func delete(_ photo: Photo, at date: Date = .now) throws {
        let ledger = try RemovalLedger(in: context)
        try requireDeletable(photo, ledger)
        if photo.starterKey != nil {
            record(.remove, about: photo.removalTarget, ledger, at: date)
        }
        context.delete(photo)
    }

    /// Destroys photos that were chosen together: all of them, or none if one is refused.
    /// One that is gone already, destroyed from another window, is as it was asked to be.
    public func delete(_ photos: [Photo], at date: Date = .now) throws {
        let ledger = try RemovalLedger(in: context)
        let standing = photos.filter { $0.modelContext != nil && !$0.isDeleted }
        for photo in standing { try requireDeletable(photo, ledger) }
        for photo in standing { try delete(photo, at: date) }
    }

    private func requireDeletable(_ photo: Photo, _ ledger: RemovalLedger) throws {
        try requireHere(photo)
        guard ledger.disposition(of: photo) != .setAside else {
            throw BookError.notInBook(.setAside)
        }
        switch photo.page {
        case .cheese(let cheese): try requireInBook(cheese, ledger)
        case .recipe(let recipe): try requireInBook(recipe, ledger)
        case nil: break
        }
    }

    public func delete(_ tasting: Tasting) throws {
        try requireInBook(pageOf: .tasting(tasting), RemovalLedger(in: context))
        context.delete(tasting)
    }

    /// Destroys a batch, with its journal.
    public func delete(_ batch: Batch) throws {
        try requireInBook(pageOf: batch, RemovalLedger(in: context))
        context.delete(batch)
    }

    public func delete(_ entry: JournalEntry) throws {
        try requireInBook(pageOf: .journalEntry(entry), RemovalLedger(in: context))
        context.delete(entry)
    }
}
