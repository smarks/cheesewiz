import Foundation
import SwiftData

/// Photos of the reader's own. `Book+Deleting.swift` has how one is deleted, and `Book.swift`
/// how one is made a page's default picture.
extension Book {
    /// Adds a photo to a page, a tasting or a journal entry: its full-size image, its
    /// thumbnail, and the date, place, caption and credit its file carried. It does not
    /// become the default picture; `PagePhotos` shows it as one while none is chosen.
    @discardableResult
    public func addPhoto(
        _ imported: ImportedPhoto,
        to owner: PhotoOwner,
        at date: Date = .now
    ) throws -> Photo {
        try requireInBook(pageOf: owner, RemovalLedger(in: context))
        let photo = inserted(Photo(createdDate: date))
        photo.caption = imported.caption ?? ""
        photo.credit = imported.credit
        photo.takenOn = imported.takenOn
        photo.latitude = imported.latitude
        photo.longitude = imported.longitude
        photo.thumbnail = imported.thumbnail
        photo.assign(to: owner)
        let original = PhotoOriginal(imageData: imported.original, createdDate: date)
        try photo.attach(inserted(original))
        return photo
    }

    /// Adds a photo in a context of its own and saves it there. That context is dropped at
    /// once and the full-size image with it, where the book's own would keep it in memory.
    /// And what the reader is typing meanwhile stays as it is, unsaved. The caller reads the
    /// book again.
    /// - Parameter save: how the context is saved.
    public func addPhotoApart(
        _ imported: ImportedPhoto,
        to owner: PhotoOwner,
        saving save: (Book) throws -> Void
    ) throws {
        // Here first: a record that is gone may not be asked who it is.
        try requirePlace(for: owner)
        let apart = Book(context: ModelContext(context.container))
        try apart.addPhoto(imported, to: apart.counterpart(of: owner))
        try save(apart)
        // Fetched again, or a tasting or a journal entry would not know of its new photo.
        _ = try counterpart(of: owner)
    }

    /// Throws if a photo cannot be added here, because the page is not in the book any more.
    public func requirePlace(for owner: PhotoOwner) throws {
        try requireInBook(pageOf: owner, RemovalLedger(in: context))
    }

    /// The same record as this context has it.
    private func counterpart(of owner: PhotoOwner) throws -> PhotoOwner {
        switch owner {
        case .cheese(let cheese): .cheese(try counterpart(of: cheese))
        case .recipe(let recipe): .recipe(try counterpart(of: recipe))
        case .tasting(let tasting): .tasting(try counterpart(of: tasting))
        case .journalEntry(let entry): .journalEntry(try counterpart(of: entry))
        }
    }

    private func counterpart<Record: BookRecord>(of record: Record) throws -> Record {
        let identifier = record.persistentModelID
        let found = try context.fetch(
            FetchDescriptor<Record>(predicate: #Predicate { $0.persistentModelID == identifier })
        )
        // Not on the disk, because saving has failed since it was made.
        guard let counterpart = found.first else { throw BookError.notInBook(.anotherContext) }
        return counterpart
    }

    /// A tasting or a journal entry whose page has not arrived yet from another device is
    /// let through.
    func requireInBook(pageOf owner: PhotoOwner, _ ledger: RemovalLedger) throws {
        switch owner {
        case .cheese(let cheese): try requireInBook(cheese, ledger)
        case .recipe(let recipe): try requireInBook(recipe, ledger)
        case .tasting(let tasting):
            try requireHere(tasting)
            if let cheese = tasting.cheese { try requireInBook(cheese, ledger) }
        case .journalEntry(let entry):
            try requireHere(entry)
            if let batch = entry.batch { try requireInBook(pageOf: batch, ledger) }
        }
    }
}
