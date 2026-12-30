import CheeseWizCore
import Foundation
import Observation

/// The photos on their way into the book, and those that were refused.
///
/// The open book holds it, and no page does. So a page that is left or turned while its
/// photos are being read still gets them, and a refusal is there when the reader is back.
@MainActor
@Observable
final class PhotoImports {
    /// Photos that were not added, and the one reason for all of them, on the page they were
    /// meant for until it is dismissed.
    struct Refusal: Identifiable {
        let id = UUID()
        fileprivate let owner: UUID
        let reason: String
        var isForSettings = false
        fileprivate var names: [String]
        /// Those that may be added yet, among them each that exists nowhere else.
        fileprivate(set) var photos: [ChosenPhoto]

        var countOfOnlyCopies: Int { photos.filter(\.isOnlyCopy).count }

        var message: String {
            if countOfOnlyCopies > 0 {
                String(localized: .photosRefusedOnlyCopy(names.count))
            } else if names.isEmpty {
                String(localized: .photosNoneAdded)
            } else if names.count == 1 {
                String(localized: .photosRefused(names[0]))
            } else {
                String(localized: .photosRefusedSeveral(names.count))
            }
        }
    }

    /// Photos chosen together, which are read one after another.
    private struct Batch {
        let owner: UUID
        /// The first is the one being read.
        var photos: [ChosenPhoto]
        var task: Task<Void, Never>?
    }

    private var refusals: [Refusal] = []
    private var batches: [UUID: Batch] = [:] {
        // Asked again with each photo, since what was granted before may have run out.
        didSet { keepAwake(!batches.isEmpty) }
    }
    /// What has been said aloud of each refusal.
    @ObservationIgnored private var told: [UUID: String] = [:]
    @ObservationIgnored private let importer: any PhotoReading
    @ObservationIgnored private let keepAwake: @MainActor (Bool) -> Void

    init(
        importer: any PhotoReading = PhotoImporter(),
        keepAwake: @escaping @MainActor (Bool) -> Void = BackgroundTime().keepAwake
    ) {
        self.importer = importer
        self.keepAwake = keepAwake
    }

    /// How many photos are still to be added to this page, tasting or journal entry.
    func count(beingAddedTo owner: PhotoOwner) -> Int {
        let identifier = owner.recordIdentifier
        return batches.values.filter { $0.owner == identifier }.map(\.photos.count).reduce(0, +)
    }

    /// How many photos would be lost if the app closed now: those on their way, and those that
    /// were refused and exist nowhere else.
    var countAtRisk: Int {
        batches.values.map(\.photos.count).reduce(0, +)
            + refusals.map(\.countOfOnlyCopies).reduce(0, +)
    }

    func refusals(for owner: PhotoOwner) -> [Refusal] {
        let identifier = owner.recordIdentifier
        return refusals.filter { $0.owner == identifier }
    }

    func dismiss(_ refusal: Refusal) {
        refusals.removeAll { $0.id == refusal.id }
        told[refusal.id] = nil
    }

    /// Whether the words of a refusal are still to be said aloud. Its row comes back with its
    /// page, and they are said once.
    func isNews(_ refusal: Refusal) -> Bool {
        told.updateValue(refusal.message, forKey: refusal.id) != refusal.message
    }

    // MARK: Adding

    /// Each photo is saved as soon as it is in the book, and one that is refused does not stop
    /// the rest. A file that is long in coming holds up only those chosen with it.
    @discardableResult
    func add(
        _ photos: [ChosenPhoto], to owner: PhotoOwner, in book: OpenBook
    ) -> Task<Void, Never> {
        let identifier = UUID()
        guard !photos.isEmpty else { return Task {} }
        // Read now, since the owner can be gone by the time its photos have been read.
        batches[identifier] = Batch(owner: owner.recordIdentifier, photos: photos)
        let task = Task {
            for (index, photo) in photos.enumerated() {
                var name = photo.name ?? String(localized: .photosUnnamed(index + 1))
                do {
                    try book.requirePlace(for: owner)
                    let file = try await photo.file()
                    name = file.name
                    let imported = try await importer.read(file.data, timeZone: .current)
                    // Canceled while it was read: its row is gone, and nobody waits for it.
                    guard batches[identifier] != nil else { return }
                    try book.add(imported, to: owner)
                } catch {
                    guard let batch = batches[identifier] else { return }
                    refuse(photo, named: name, because: error, for: batch.owner)
                }
                batches[identifier]?.photos.removeFirst()
            }
            batches[identifier] = nil
        }
        batches[identifier]?.task = task
        return task
    }

    /// Lets go of the photos on their way to this page, except one that exists nowhere else.
    func cancel(for owner: PhotoOwner) {
        let identifier = owner.recordIdentifier
        for (key, batch) in batches where batch.owner == identifier {
            batches[key] = nil
            batch.task?.cancel()
            for photo in batch.photos where photo.isOnlyCopy {
                refuse(photo, named: "", because: CancellationError(), for: identifier)
            }
        }
    }

    func tryAgain(_ refusal: Refusal, for owner: PhotoOwner, in book: OpenBook) {
        dismiss(refusal)
        add(refusal.photos, to: owner, in: book)
    }

    // MARK: Refusing

    /// For a choice that failed before there was a photo to name.
    func refuseChoice(
        because reason: String, isForSettings: Bool = false, for owner: PhotoOwner
    ) {
        let identifier = owner.recordIdentifier
        refusals.removeAll {
            $0.owner == identifier && $0.names.isEmpty && $0.reason == reason
        }
        refusals.append(
            Refusal(
                owner: identifier, reason: reason, isForSettings: isForSettings, names: [],
                photos: []
            )
        )
    }

    private func refuse(
        _ photo: ChosenPhoto, named name: String, because error: any Error, for owner: UUID
    ) {
        let reason = error.importReason
        // One that never came is not here to be tried again, whatever it was.
        let isHere = !(error is ChosenPhotoError)
        let offered = error.isWorthAnotherTry || photo.isOnlyCopy && isHere ? [photo] : []
        // Only copies have a row of their own, with other words and another button.
        let standing = refusals.firstIndex { refusal in
            refusal.owner == owner && refusal.reason == reason && !refusal.names.isEmpty
                && refusal.photos.isEmpty == offered.isEmpty
                && (refusal.countOfOnlyCopies > 0) == offered.contains(where: \.isOnlyCopy)
        }
        if let standing {
            refusals[standing].names.append(name)
            refusals[standing].photos += offered
        } else {
            refusals.append(
                Refusal(owner: owner, reason: reason, names: [name], photos: offered)
            )
        }
    }
}

extension Error {
    /// Why a photo was not added.
    fileprivate var importReason: String {
        switch self {
        case let error as PhotoImportError: String(localized: error.reason)
        case let error as BookError: String(localized: error.reason)
        case let error as ChosenPhotoError: String(localized: error.reason)
        case is CancellationError: String(localized: .photosReasonCanceled)
        default: localizedDescription
        }
    }

    /// Whether the same photo could be added a moment later: once its file has come down, say,
    /// or its page is back in the book. No second look makes a picture of a text.
    fileprivate var isWorthAnotherTry: Bool {
        switch self {
        case let error as PhotoImportError: ![.unsupportedKind, .raw, .tooLarge].contains(error)
        case let error as ChosenPhotoError:
            switch error {
            case .notHandedOver: true
            case .didNotArrive: false
            }
        default: true
        }
    }
}

extension PhotoImportError {
    /// Without a default, so that a new case does not compile until it has its sentence.
    var reason: LocalizedStringResource {
        switch self {
        case .empty: .photosReasonEmpty
        case .unsupportedKind: .photosReasonNotAPicture
        case .raw: .photosReasonRaw
        case .damaged: .photosReasonDamaged
        case .tooLarge: .photosReasonTooLarge
        case .conversionFailed: .photosReasonNotConverted
        }
    }
}

extension PhotoOwner {
    var recordIdentifier: UUID {
        switch self {
        case .cheese(let cheese): cheese.recordIdentifier
        case .recipe(let recipe): recipe.recordIdentifier
        case .tasting(let tasting): tasting.recordIdentifier
        case .journalEntry(let entry): entry.recordIdentifier
        }
    }
}
