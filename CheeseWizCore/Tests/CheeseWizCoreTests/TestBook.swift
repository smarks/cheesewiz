import Foundation
import CoreData
import SwiftData
import Testing

@testable import CheeseWizCore

/// An empty book in memory. Records are made the way the app makes them, through `Book`;
/// a test that needs a record the app could not make, such as one with a chosen date or a
/// starter key, builds it and hands it to `insert`.
struct TestBook {
    let container: ModelContainer
    let context: ModelContext
    let book: Book
    let kinds: AttributeKinds

    init() throws {
        container = try BookContainer.make(at: .inMemory, sync: .off)
        context = ModelContext(container)
        book = Book(context: context)
        kinds = try AttributeKinds.bundled()
    }

    func kind(_ key: String) throws -> AttributeKind {
        try #require(kinds.kind(forKey: key))
    }

    @discardableResult
    func insert<Record: BookRecord>(_ record: Record) -> Record {
        book.inserted(record)
    }

    func addCheese(named name: String = "Comté") -> Cheese {
        book.addCheese(named: name)
    }

    func addValue(
        kindKey: String,
        named name: String,
        tickedOn cheese: Cheese
    ) throws -> AttributeValue {
        let value = try book.value(ofKind: kind(kindKey), named: name)
        try book.tick(value, on: cheese)
        return value
    }

    func addRecipe(named name: String, kind: RecipeKind, for cheese: Cheese) throws -> Recipe {
        try book.addRecipe(named: name, kind: kind, for: cheese)
    }

    /// A photo with its original.
    func addPhoto(to owner: PhotoOwner) throws -> Photo {
        let photo = Photo()
        context.insert(photo)
        photo.assign(to: owner)
        let original = PhotoOriginal(imageData: Data([1, 2, 3]))
        context.insert(original)
        try photo.attach(original)
        return photo
    }

    @discardableResult
    func addTasting(
        to cheese: Cheese, rated rating: StarRating? = nil, on day: Day = .today
    ) throws -> Tasting {
        let tasting = try book.addTasting(to: cheese, on: day)
        tasting.rating = rating
        return tasting
    }

    func addBatch(to cheese: Cheese, following recipe: Recipe? = nil) throws -> Batch {
        let batch = try book.addBatch(to: cheese)
        try book.setRecipe(recipe, followedBy: batch)
        return batch
    }

    func addJournalEntry(to batch: Batch) throws -> JournalEntry {
        try book.addJournalEntry(to: batch)
    }

    /// A starter cheese, as seeding makes one.
    @discardableResult
    func starterCheese(
        _ key: String = "cheese.comte",
        named name: String = "Comté",
        created seconds: TimeInterval = 0
    ) throws -> Cheese {
        insert(try Cheese(starterKey: try StarterKey(key), name: name, createdDate: moment(seconds)))
    }

    /// A starter photo on a cheese's own page.
    func starterPhoto(_ key: String, on cheese: Cheese) throws -> Photo {
        let photo = insert(try Photo(starterKey: try StarterKey(key)))
        photo.assign(to: .cheese(cheese))
        return photo
    }

    /// What a later version of the app leaves behind: a record with an action this one
    /// does not know.
    func setAside(_ target: RemovalTarget, at date: Date = .now) {
        insert(Removal(target: target, action: .unknown("archive"), createdDate: date))
    }

    /// Every removal in the book, oldest first, as "action target".
    func removals() throws -> [String] {
        try context.fetch(FetchDescriptor<Removal>(sortBy: [SortDescriptor(\.createdDate)]))
            .map { "\($0.action.storedKey) \($0.target)" }
    }

    /// The same, each with its date as seconds: "action target @seconds".
    func datedRemovals() throws -> [String] {
        try context.fetch(FetchDescriptor<Removal>(sortBy: [SortDescriptor(\.createdDate)]))
            .map { "\($0.action.storedKey) \($0.target) @\($0.createdDate.timeIntervalSinceReferenceDate)" }
    }

    /// Every record of one model, read from the store by a context of its own, so that
    /// what is seen is what was saved.
    func saved<Record: PersistentModel>(_ model: Record.Type) throws -> [Record] {
        try ModelContext(container).fetch(FetchDescriptor<Record>())
    }
}

/// A moment so many seconds after the reference date, for records whose order matters.
func moment(_ seconds: TimeInterval) -> Date {
    Date(timeIntervalSinceReferenceDate: seconds)
}

/// A day of the logs, such as "2026-10-03".
func day(_ text: String) throws -> Day {
    Day(of: try Date(text, strategy: .iso8601.year().month().day()), in: .gmt)
}

/// The photo a page names as its default, if its gallery shows that photo. Nil while none is
/// named, where the app shows the first that was added: see `PagePhotos`.
func defaultPhoto(of cheese: Cheese) throws -> Photo? {
    let snapshot = try Book(context: try #require(cheese.modelContext)).snapshot()
    return snapshot.gallery(of: cheese).first {
        $0.recordIdentifier == cheese.defaultPhotoIdentifier
    }
}

func defaultPhoto(of recipe: Recipe) throws -> Photo? {
    let snapshot = try Book(context: try #require(recipe.modelContext)).snapshot()
    return snapshot.gallery(of: recipe).first {
        $0.recordIdentifier == recipe.defaultPhotoIdentifier
    }
}

/// Runs the body with a new, empty folder, and removes the folder whether or not the body
/// threw.
func withTemporaryFolder<Value>(_ body: (URL) throws -> Value) throws -> Value {
    let folder = FileManager.default.temporaryDirectory
        .appending(path: "CheeseWizCoreTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let outcome = Result { try body(folder) }
    // Reported on its own, so that it cannot hide what the body threw.
    #expect(throws: Never.self) { try FileManager.default.removeItem(at: folder) }
    return try outcome.get()
}

struct NoSuchAttribute: Error {
    let entity: String
    let attribute: String
}

/// One record for `writeStore`: its model, and its stored values by attribute name.
struct StoreRow {
    let model: any PersistentModel.Type
    let values: [String: any Sendable]

    init(_ model: any PersistentModel.Type, _ values: [String: any Sendable]) {
        self.model = model
        self.values = values
    }
}

/// Makes a store holding these records, written through Core Data and not through the
/// models here, so that a test can give one a value this version of the app would never
/// write. It stands in for what a later version has synced. The store is closed before
/// this returns.
func writeStore(at address: URL, holding rows: [StoreRow]) throws {
    let model = try #require(NSManagedObjectModel.makeManagedObjectModel(for: BookSchemaV1.models))
    let entries = try rows.map { row -> (entity: String, values: [String: any Sendable]) in
        let name = Schema.entityName(for: row.model)
        let entity = try #require(model.entitiesByName[name])
        // Setting a value under a name the entity lacks would end the process, not the test.
        for attribute in row.values.keys where entity.attributesByName[attribute] == nil {
            throw NoSuchAttribute(entity: name, attribute: attribute)
        }
        return (name, row.values)
    }
    let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
    let store = try coordinator.addPersistentStore(type: .sqlite, at: address)
    let context = NSManagedObjectContext(.privateQueue)
    context.persistentStoreCoordinator = coordinator
    try context.performAndWait {
        for entry in entries {
            NSEntityDescription.insertNewObject(forEntityName: entry.entity, into: context)
                .setValuesForKeys(entry.values)
        }
        try context.save()
    }
    try coordinator.remove(store)
}

/// Every order of a few items.
func permutations<Element>(of items: [Element]) -> [[Element]] {
    guard items.count > 1 else { return [items] }
    return items.indices.flatMap { index -> [[Element]] in
        var rest = items
        let head = rest.remove(at: index)
        return permutations(of: rest).map { [head] + $0 }
    }
}

/// Many orders of a list too long to try every one: as given, reversed, each turned to
/// start at every item, and shuffles that are the same on every run.
func manyOrders<Element>(of items: [Element], shuffles: Int = 300) -> [[Element]] {
    var orders: [[Element]] = []
    for start in items.indices {
        let turned = Array(items[start...] + items[..<start])
        orders.append(turned)
        orders.append(turned.reversed())
    }
    var generator = RepeatableGenerator(state: 0x9E37_79B9_7F4A_7C15)
    for _ in 0..<shuffles { orders.append(items.shuffled(using: &generator)) }
    return orders
}

/// Random numbers that are the same on every run, so that a test's shuffles are too.
struct RepeatableGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        var mixed = state
        mixed ^= mixed >> 33
        mixed = mixed &* 0xFF51_AFD7_ED55_8CCD
        mixed ^= mixed >> 33
        return mixed
    }
}
