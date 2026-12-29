import Foundation
import SwiftData

/// Seeding: putting the starter cheeses into the book, and bringing back those the
/// reader deleted. Each device seeds for itself, so a book that syncs can come to hold
/// two copies of a cheese; the pass folds them.
extension Book {
    /// Seeds each version of the starter cheeses that the book holds no receipt for, and
    /// leaves a receipt for it. Whatever is removed or set aside is skipped. False when
    /// the book has received every version, and then nothing is written.
    ///
    /// It is all or nothing. If anything fails, a photo's file that cannot be read among
    /// them, every record this call made is taken out again and no receipt is left.
    @discardableResult
    public func seed(_ content: StarterContent, at date: Date = .now) throws -> Bool {
        let unseeded = try versionsWithoutReceipt(among: content.set.versions)
        guard !unseeded.isEmpty else { return false }
        try seeding(content, at: date) { run in try run.seed(unseeded) }
        return true
    }

    private func versionsWithoutReceipt(among versions: some Sequence<Int>) throws -> Set<Int> {
        let received = try context.fetch(FetchDescriptor<StarterReceipt>()).map(\.starterVersion)
        return Set(versions).subtracting(received)
    }

    /// Settings → Starter cheeses: brings these starter cheeses back. One in Deleted
    /// returns as it was. One that is gone from the store is seeded again, without any
    /// photo or tick of it that was removed earlier. One set aside by a later version of
    /// the app is left as it is. A cheese named twice counts once.
    ///
    /// Every version up to the latest of these cheeses' own that the book holds no receipt
    /// for has never been seeded here. Each is seeded first, whole and with its receipt,
    /// as the row on an empty book's Contents does it. The seeding
    /// that follows the first import from iCloud then adds none of their cheeses a
    /// second time, nor any earlier version's value that a restored cheese is ticked
    /// with.
    ///
    /// Like seeding it is all or nothing.
    public func restoreStarterCheeses(
        _ cheeses: [StarterCheese],
        from content: StarterContent,
        at date: Date = .now
    ) throws {
        guard let latest = cheeses.map(\.since).max() else { return }
        let unseeded = try versionsWithoutReceipt(
            among: content.set.versions.filter { $0 <= latest }
        )
        let starterCheeses = FetchDescriptor<Cheese>(predicate: #Predicate { $0.starterKey != nil })
        let inStore = Set(
            try context.fetch(starterCheeses).filter(\.hasArrived).compactMap(\.starterKey)
        )
        try seeding(content, at: date) { run in
            try run.seed(unseeded)
            // Each cheese once: the removals were read before this call began, so a
            // second restore of one cheese would not see the first.
            var named = Set<StarterKey>()
            let restorable = cheeses.filter { cheese in
                run.disposition(of: .starter(cheese.key)) != .setAside
                    && named.insert(cheese.key).inserted
            }
            // Not one this call has made already, by seeding its version just now.
            for cheese in restorable
            where !inStore.contains(cheese.key.text) && !run.hasMade(cheese) {
                try run.make(cheese)
            }
            // Last, since nothing after it can fail: a restore is never left behind for
            // a cheese that was not seeded.
            for cheese in restorable {
                record(.restore, about: .starter(cheese.key), run.ledger, at: date)
            }
        }
    }

    /// What the row on an empty book's Contents asks for, and the whole of Settings →
    /// Starter cheeses at once: every starter cheese the book lacks. A version never
    /// seeded is seeded with its receipt, so that it is not seeded a second time later.
    public func addStarterCheeses(from content: StarterContent, at date: Date = .now) throws {
        try seed(content, at: date)
        let missing = try snapshot().missingStarterCheeses(of: content)
        try restoreStarterCheeses(missing, from: content, at: date)
    }

    private func seeding(
        _ content: StarterContent,
        at date: Date,
        _ body: (SeedingRun) throws -> Void
    ) throws {
        let run = try SeedingRun(book: self, content: content, date: date)
        do {
            try body(run)
        } catch {
            // Nothing half made is left for the next save to keep.
            run.takeBackEverything()
            throw error
        }
    }
}

/// One call's worth of seeding: what it has made so far, and what the book held when it
/// began.
private final class SeedingRun {
    private let book: Book
    private let content: StarterContent
    private let date: Date
    let ledger: RemovalLedger
    /// The standing value that stands for each starter key the book already holds.
    private let valuesInStore: [String: AttributeValue]
    private var madeValues: [StarterKey: AttributeValue] = [:]
    private var madeCheeses = Set<StarterKey>()
    private var made: [any PersistentModel] = []
    /// The cheeses the book already held that had no default picture until this call
    /// gave them one.
    private var givenDefault: [Cheese] = []

    init(book: Book, content: StarterContent, date: Date) throws {
        let ledger = try RemovalLedger(in: book.context)
        let reading = try ValueReading(in: book.context, ledger: ledger)
        var valuesInStore: [String: AttributeValue] = [:]
        // The standing values come in the order that picks a keeper, so of two that are
        // still to be folded, the keeper-to-be is taken.
        for keeper in reading.standing {
            for copy in reading.family(of: keeper) {
                guard let key = copy.starterKey, valuesInStore[key] == nil else { continue }
                valuesInStore[key] = keeper
            }
        }
        self.book = book
        self.content = content
        self.date = date
        self.ledger = ledger
        self.valuesInStore = valuesInStore
    }

    func disposition(of target: RemovalTarget) -> RemovalLedger.Disposition {
        ledger.disposition(of: target)
    }

    @discardableResult
    func insert<Record: BookRecord>(_ record: Record) -> Record {
        made.append(record)
        return book.inserted(record)
    }

    /// Everything new in these versions, and a receipt for each.
    func seed(_ unseeded: Set<Int>) throws {
        for value in content.set.values where unseeded.contains(value.since) {
            try make(value)
        }
        for cheese in content.set.cheeses where unseeded.contains(cheese.since) {
            try makeUnlessRemoved(cheese)
        }
        // A photo added in a later version to a cheese the book already has.
        for photo in content.photos.entries where unseeded.contains(photo.since) {
            try addToCheeseInStore(photo)
        }
        // Last, so that no receipt is made for a version only partly seeded.
        for version in unseeded.sorted() {
            insert(StarterReceipt(starterVersion: version, createdDate: date))
        }
    }

    func hasMade(_ cheese: StarterCheese) -> Bool {
        madeCheeses.contains(cheese.key)
    }

    func takeBackEverything() {
        for record in made { book.context.delete(record) }
        for cheese in givenDefault { cheese.defaultPhotoIdentifier = nil }
    }

    /// Nil for a value that is removed or set aside.
    @discardableResult
    private func make(_ entry: StarterValue) throws -> AttributeValue? {
        guard disposition(of: .starter(entry.key)) == .inBook else { return nil }
        let value = insert(
            try AttributeValue(starterKey: entry.key, name: entry.name, createdDate: date)
        )
        value.place = entry.place
        madeValues[entry.key] = value
        return value
    }

    private func makeUnlessRemoved(_ entry: StarterCheese) throws {
        guard disposition(of: .starter(entry.key)) == .inBook else { return }
        try make(entry)
    }

    /// A starter cheese, whole: its text, each of its ticks and photos that is not
    /// removed or set aside, and the first of those photos as its default picture.
    func make(_ entry: StarterCheese) throws {
        let cheese = insert(
            try Cheese(
                starterKey: entry.key,
                name: entry.name,
                about: entry.about,
                createdDate: date
            )
        )
        madeCheeses.insert(entry.key)
        var ticked: [AttributeValue] = []
        for value in entry.values
        where disposition(of: .starterTick(cheese: entry.key, value: value.key)) == .inBook {
            // Two starter values merged by hand are one value in the book.
            guard let record = try valueToTick(for: value),
                !ticked.contains(where: { $0 === record })
            else { continue }
            ticked.append(record)
        }
        cheese.attributeValues = ticked
        let photos = try content.photos(of: entry).compactMap { try makePhoto($0, on: cheese) }
        cheese.defaultPhotoIdentifier = photos.first?.recordIdentifier
    }

    /// The record a starter value is ticked as: one made by this call, else the one the
    /// book already has, else a new one. A cheese that comes in a later version than
    /// its values is ticked with the values the book has had since.
    private func valueToTick(for entry: StarterValue) throws -> AttributeValue? {
        try madeValues[entry.key] ?? valuesInStore[entry.key.text] ?? make(entry)
    }

    /// Adds a photo to the copy of its cheese that the book already has: the one created
    /// first, which is the keeper once the copies are folded. Skipped when this call made
    /// the cheese, which then has the photo; when the book has no copy; and when that
    /// copy holds the photo already. A cheese that had no photo at all takes it as its
    /// default picture, as a cheese seeded whole takes its first, unless it names one
    /// already: a default whose photo is not here may be a choice made on another device,
    /// with the photo still on its way, and cannot be told from one whose photo was
    /// deleted.
    private func addToCheeseInStore(_ entry: StarterPhoto) throws {
        guard !madeCheeses.contains(entry.cheese) else { return }
        let cheeseKey = entry.cheese.text
        let copies = FetchDescriptor<Cheese>(predicate: #Predicate { $0.starterKey == cheeseKey })
        let states = RecordStates(try book.context.fetch(copies), ledger: ledger)
        guard let cheese = states.standing.first ?? states.deleted.first else { return }
        let photoKey = entry.key.text
        // A photo that a failed call made and took back is still listed until the save,
        // so only the photos that are there to show are asked.
        let held = (cheese.photos ?? []).filter(\.isPresent)
        guard !held.contains(where: { $0.starterKey == photoKey }) else { return }
        let takesDefault = cheese.defaultPhotoIdentifier == nil
            && !cheese.galleryPhotos.contains(where: \.isPresent)
        if let photo = try makePhoto(entry, on: cheese), takesDefault {
            givenDefault.append(cheese)
            cheese.defaultPhotoIdentifier = photo.recordIdentifier
        }
    }

    /// Nil for a photo that is removed or set aside.
    @discardableResult
    private func makePhoto(_ entry: StarterPhoto, on cheese: Cheese) throws -> Photo? {
        guard disposition(of: .starter(entry.key)) == .inBook else { return nil }
        let image = try content.photos.image(entry.file)
        let thumbnail = try content.photos.thumbnail(image)
        let photo = insert(try Photo(starterKey: entry.key, createdDate: date))
        photo.caption = entry.caption
        photo.thumbnail = thumbnail
        photo.credit = entry.author
        photo.license = entry.license
        photo.licenseURL = entry.licenseLink
        photo.changesMade = entry.changes
        photo.sourceURL = entry.sourceURL
        photo.assign(to: .cheese(cheese))
        try photo.attach(insert(PhotoOriginal(imageData: image, createdDate: date)))
        return photo
    }
}
