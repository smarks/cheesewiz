import Foundation
import SwiftData

/// The book as it stands: what is in it, what is in Deleted, and which values each cheese
/// shows. The removals and the merged-into marks are read once, when the snapshot is
/// made, so a screen makes one and asks it everything it needs.
///
/// Make a new snapshot after any change to the book. An old one is not simply the book as
/// it was: its lists of pages and of Deleted, their order, and the names it orders values
/// by stay as they were, while the ticks and the logs, which it reads from the records
/// themselves, show the change, judged by the removals and folds of before.
public struct BookSnapshot {
    let context: ModelContext
    /// Kept for the same reason the book keeps it: a snapshot can outlive the book
    /// that made it, and its records cannot be read once their container is gone.
    private let container: ModelContainer
    private let ledger: RemovalLedger
    private let cheeseStates: RecordStates<Cheese>
    private let values: ValueReading
    private let catalog: ValueCatalog
    private let pageNumbers: [ObjectIdentifier: Int]
    private let recipesInBook: Set<ObjectIdentifier>

    /// The pages of the book, in page order.
    public let cheeses: [Cheese]
    /// Every recipe in the book, A to Z.
    public let recipes: [Recipe]
    /// The cheeses in Deleted, A to Z. A copy folded into another is part of its entry.
    public let deletedCheeses: [Cheese]
    /// The recipes in Deleted, A to Z.
    public let deletedRecipes: [Recipe]

    /// The count shown beside Deleted at the foot of Contents.
    public var deletedCount: Int {
        deletedCheeses.count + deletedRecipes.count
    }

    init(in context: ModelContext) throws {
        let ledger = try RemovalLedger(in: context)
        cheeseStates = RecordStates(try context.fetch(FetchDescriptor<Cheese>()), ledger: ledger)
        values = try ValueReading(in: context, ledger: ledger)
        let knownKinds = Set(try AttributeKinds.bundled().all.map(\.key))
        catalog = ValueCatalog(standing: values.standing, ofKinds: knownKinds)
        cheeses = NameOrder.sorted(cheeseStates.standing, by: \.name)
        deletedCheeses = NameOrder.sorted(cheeseStates.deleted, by: \.name)
        let allRecipes = Dictionary(
            grouping: try context.fetch(FetchDescriptor<Recipe>()),
            by: { ledger.disposition(of: $0) }
        )
        recipes = NameOrder.sorted(allRecipes[.inBook] ?? [], by: \.name)
        deletedRecipes = NameOrder.sorted(allRecipes[.removed] ?? [], by: \.name)
        pageNumbers = Dictionary(
            uniqueKeysWithValues: cheeses.enumerated().map { (ObjectIdentifier($1), $0 + 1) }
        )
        recipesInBook = Set(recipes.map(ObjectIdentifier.init))
        self.context = context
        container = context.container
        self.ledger = ledger
    }

    // MARK: Values and tags

    /// The values of one kind that a picker or a list offers, in name order.
    public func values(ofKind kind: AttributeKind) -> [AttributeValue] {
        catalog.values(ofKindKey: kind.key)
    }

    /// The value of this kind that has this name, however it was typed, or nil when the
    /// book has none. Nothing is made, so a screen can ask on every keystroke; when the
    /// reader commits the name, `Book.value(ofKind:named:)` gives this value or a new one.
    public func value(ofKind kind: AttributeKind, named typed: String) -> AttributeValue? {
        TypedName(showing: typed).flatMap {
            catalog.value(ofKindKey: kind.key, foldedName: $0.folded)
        }
    }

    /// Why what was typed cannot be the name of a value or a tag, or nil when it can.
    /// `Book.value(ofKind:named:)` throws the same error for the same text, so a screen
    /// can disable its Add row, and say why, before the reader commits the name.
    public func problem(withName typed: String) -> BookError? {
        TypedName(showing: typed) == nil ? .emptyName : nil
    }

    /// The values of one kind narrowed by what the reader has typed, for the picker's
    /// search field and the tag suggestions: those whose names hold the text, in name
    /// order. The text is read as a name is, so that what finds a value here is what
    /// would name it. Text that shows nothing, which could name no value, narrows
    /// nothing.
    public func values(ofKind kind: AttributeKind, matching typed: String) -> [AttributeValue] {
        guard let name = TypedName(showing: typed) else { return values(ofKind: kind) }
        return catalog.values(ofKindKey: kind.key, holding: name.folded)
    }

    /// The values and tags a cheese's page shows, of every kind this version of the app
    /// knows, in name order. A tick on a folded copy shows as its keeper, once. A value
    /// of a kind added by a later version is left out: there is no row to show it in.
    public func values(tickedOn cheese: Cheese) -> [AttributeValue] {
        entries(tickedOn: cheese).map(\.value)
    }

    func entries(tickedOn cheese: Cheese) -> [ValueCatalog.Entry] {
        catalog.entries(of: values.shown(on: cheese))
    }

    /// The pages that show this value: those ticked with it or with a copy folded into
    /// it, in page order. Empty for a value that is not in the book.
    public func cheeses(tickedWith value: AttributeValue) -> [Cheese] {
        guard let keeper = values.keeper(of: value) else { return [] }
        let family = values.family(of: keeper)
        var seen = Set<ObjectIdentifier>()
        return family.flatMap { $0.cheeses ?? [] }
            .compactMap { cheese -> (page: Int, cheese: Cheese)? in
                guard seen.insert(ObjectIdentifier(cheese)).inserted,
                    let page = pageNumbers[ObjectIdentifier(cheese)],
                    values.shows(family, on: cheese)
                else { return nil }
                return (page, cheese)
            }
            .sorted { $0.page < $1.page }
            .map(\.cheese)
    }

    // MARK: A page and its copies

    /// The page that shows what is on this cheese: the cheese itself, or the keeper it is
    /// folded into. A tasting, a batch or a photo can be on a folded copy, and this is
    /// the page it is read on. Nil for a cheese that is not in the book.
    public func page(showing cheese: Cheese) -> Cheese? {
        cheeseStates.keeper(of: cheese)
    }

    // MARK: Starter cheeses

    /// The starter cheeses that are not in the book and that Settings → Starter cheeses
    /// can bring back, in name order: those in Deleted, those deleted permanently, and
    /// any that were never seeded. A cheese set aside by a later version of the app is
    /// not offered. An empty book's Contents offers the starter cheeses when this lists
    /// any.
    public func missingStarterCheeses(of content: StarterContent) -> [StarterCheese] {
        let inBook = Set(cheeseStates.standing.compactMap(\.starterKey))
        return content.set.cheeses
            .filter { !inBook.contains($0.key.text) }
            .filter { ledger.disposition(of: .starter($0.key)) != .setAside }
            .map { (foldedName: NameFolding.fold($0.name), cheese: $0) }
            .sorted { ($0.foldedName, $0.cheese.id) < ($1.foldedName, $1.cheese.id) }
            .map(\.cheese)
    }

    // MARK: Turning pages

    /// The page's number, counted from 1 in page order. Nil for a cheese that is not a
    /// page of the book: one in Deleted, set aside, or folded behind its keeper.
    public func pageNumber(of cheese: Cheese) -> Int? {
        pageNumbers[ObjectIdentifier(cheese)]
    }

    /// The next page. Nil on the last page, and for a cheese that is not a page.
    public func page(after cheese: Cheese) -> Cheese? {
        // A page's number is the position after it in the list, which counts from 0.
        guard let number = pageNumber(of: cheese), number < cheeses.count else { return nil }
        return cheeses[number]
    }

    /// The previous page. Nil on page 1, and for a cheese that is not a page.
    public func page(before cheese: Cheese) -> Cheese? {
        guard let number = pageNumber(of: cheese), number > 1 else { return nil }
        return cheeses[number - 2]
    }

    /// What the app opens on, given the record identifier of the page last read on this
    /// device: that page, or the keeper it has since been folded into; page 1 when there
    /// is none, or it is no longer in the book; Contents when the book is empty.
    public func opening(lastRead identifier: UUID?) -> Opening {
        guard let first = cheeses.first else { return .contents }
        let lastRead = identifier.flatMap(cheeseStates.record(withIdentifier:))
        return .page(lastRead.flatMap(cheeseStates.keeper(of:)) ?? first)
    }

    // MARK: Deleted

    /// One entry of the Deleted list: the cheese, first, and the copies folded into it.
    func entry(ofDeleted cheese: Cheese) -> [Cheese] {
        cheeseStates.family(of: cheese)
    }

    // MARK: Recipes

    /// The recipes on a cheese's Recipes screen, A to Z: those linked to it and in the book.
    public func recipes(of cheese: Cheese) -> [Recipe] {
        NameOrder.sorted((cheese.recipes ?? []).filter(isInBook), by: \.name)
    }

    /// The pages a recipe is linked to, in page order.
    public func cheeses(of recipe: Recipe) -> [Cheese] {
        (recipe.cheeses ?? [])
            .compactMap { cheese in pageNumbers[ObjectIdentifier(cheese)].map { (page: $0, cheese) } }
            .sorted { $0.page < $1.page }
            .map(\.1)
    }

    /// The make recipe a batch followed, while that recipe is in the book.
    public func recipe(followedBy batch: Batch) -> Recipe? {
        batch.recipe.flatMap { isInBook($0) ? $0 : nil }
    }

    private func isInBook(_ recipe: Recipe) -> Bool {
        recipesInBook.contains(ObjectIdentifier(recipe))
    }

    // MARK: Logs

    /// The tastings a cheese's page lists, newest first.
    public func tastings(of cheese: Cheese) -> [Tasting] {
        LogOrder.newestFirst(cheese.tastings ?? [], dated: \.day)
    }

    /// The page's summary rating: the mean of its rated tastings, to the half star. Nil
    /// when none of them is rated.
    public func averageRating(of cheese: Cheese) -> AverageRating? {
        AverageRating(of: tastings(of: cheese).compactMap(\.rating))
    }

    /// The batches a cheese's page lists, the latest made first.
    public func batches(of cheese: Cheese) -> [Batch] {
        LogOrder.newestFirst(cheese.batches ?? [], dated: \.dayMade)
    }

    /// A batch's journal, from its first day on.
    public func journalEntries(of batch: Batch) -> [JournalEntry] {
        LogOrder.newestFirst(batch.journalEntries ?? [], dated: \.day).reversed()
    }

    // MARK: Photos

    /// The photos a cheese's gallery shows: its own and those of its tastings and journal
    /// entries, less any starter photo that was removed. A second copy of a starter
    /// cheese arrives with all its photos, and the removal is what says one should not
    /// show.
    public func gallery(of cheese: Cheese) -> [Photo] {
        cheese.galleryPhotos.filter(ledger.shows)
    }

    /// The photos a recipe's page shows.
    public func gallery(of recipe: Recipe) -> [Photo] {
        (recipe.photos ?? []).filter(ledger.shows)
    }

    /// The photos shown with one tasting.
    public func photos(of tasting: Tasting) -> [Photo] {
        (tasting.photos ?? []).filter(ledger.shows)
    }

    /// The photos shown with one journal entry.
    public func photos(of entry: JournalEntry) -> [Photo] {
        (entry.photos ?? []).filter(ledger.shows)
    }
}

/// What the app opens on.
public enum Opening: Equatable {
    case page(Cheese)
    /// The book is empty.
    case contents
}
