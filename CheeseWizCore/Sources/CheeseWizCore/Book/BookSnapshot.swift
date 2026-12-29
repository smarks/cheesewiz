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
        catalog = ValueCatalog(standing: values.standing)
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
        self.ledger = ledger
    }

    // MARK: Values and tags

    /// The values of one kind that a picker or a list offers, in name order.
    public func values(ofKind kind: AttributeKind) -> [AttributeValue] {
        catalog.values(ofKindKey: kind.key)
    }

    /// The values and tags a cheese's page shows, of every kind, in name order. A tick on
    /// a folded copy shows as its keeper, once.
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
        LogOrder.newestFirst(cheese.tastings ?? [], dated: \.date)
    }

    /// The batches a cheese's page lists, the latest made first.
    public func batches(of cheese: Cheese) -> [Batch] {
        LogOrder.newestFirst(cheese.batches ?? [], dated: \.madeOn)
    }

    /// A batch's journal, from its first day on.
    public func journalEntries(of batch: Batch) -> [JournalEntry] {
        LogOrder.newestFirst(batch.journalEntries ?? [], dated: \.date).reversed()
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

    /// The default picture of each of these cheeses that has one, by the cheese's record
    /// identifier. A cheese has none when it chose none, and when the photo it chose is
    /// gone, is no longer in its gallery, or was removed.
    ///
    /// The photos are fetched by their identifiers in one read, and each is asked for its
    /// page, so a row of search results costs the same whatever the cheeses have logged.
    public func defaultPhotos(of cheeses: [Cheese]) throws -> [UUID: Photo] {
        var choosers: [UUID: [Cheese]] = [:]
        for cheese in cheeses {
            if let chosen = cheese.defaultPhotoIdentifier { choosers[chosen, default: []].append(cheese) }
        }
        guard !choosers.isEmpty else { return [:] }
        let chosen = Array(choosers.keys)
        let photos = try context.fetch(
            FetchDescriptor<Photo>(predicate: #Predicate { chosen.contains($0.recordIdentifier) })
        )
        var defaults: [UUID: Photo] = [:]
        for photo in photos where ledger.shows(photo) {
            for cheese in choosers[photo.recordIdentifier] ?? [] where photo.isInGallery(of: cheese) {
                defaults[cheese.recordIdentifier] = photo
            }
        }
        return defaults
    }

    public func defaultPhoto(of cheese: Cheese) throws -> Photo? {
        try defaultPhotos(of: [cheese])[cheese.recordIdentifier]
    }

    /// A recipe's default picture, chosen from the recipe's own photos.
    public func defaultPhoto(of recipe: Recipe) -> Photo? {
        guard let chosen = recipe.defaultPhotoIdentifier else { return nil }
        return gallery(of: recipe).first { $0.recordIdentifier == chosen }
    }
}

/// What the app opens on.
public enum Opening: Equatable {
    case page(Cheese)
    /// The book is empty.
    case contents
}
