import CheeseWizCore
import Foundation

extension Photo {
    /// What VoiceOver calls the photo: its caption, or the day it was taken.
    var spokenName: String {
        captionToShow ?? dayTaken ?? String(localized: .photosNoCaption)
    }

    /// Nil for one that is empty or only spaces.
    var captionToShow: String? {
        caption.contains { !$0.isWhitespace } ? caption : nil
    }

    /// "Photo taken May 3, 2024".
    var dayTaken: String? {
        takenOn.map { String(localized: .photosTakenOn($0.formatted(date: .long, time: .omitted))) }
    }

    /// The name of the place, or where on Earth it is for a photo whose file gave no more.
    var place: String? {
        if let placeName { return placeName }
        guard let latitude, let longitude else { return nil }
        return String(
            localized: .photosPlaceCoordinates(Self.degrees(latitude), Self.degrees(longitude))
        )
    }

    /// The tasting or the journal note that the photo is on. Nil for one of the page's own.
    var origin: String? {
        if let tasting { return String(localized: .photosFromTasting(tasting.day.formatted(.long))) }
        if let journalEntry {
            return String(localized: .photosFromJournal(journalEntry.day.formatted(.long)))
        }
        return nil
    }

    /// Who made a photo that came with the app, and its license, which asks for both to be
    /// told. Nil for the reader's own.
    var starterCredit: String? {
        licensed?.credit
    }

    /// To about a hundred meters.
    private static func degrees(_ angle: Double) -> String {
        Measurement(value: angle, unit: UnitAngle.degrees).formatted(
            .measurement(width: .narrow, numberFormatStyle: .number.precision(.fractionLength(3)))
        )
    }
}

extension PhotoLicense {
    fileprivate var credit: String { String(localized: .photosCredit(author, name)) }

    /// All the license asks to be told, for the text that goes with a shared file.
    func credit(for file: String) -> String {
        [
            file, credit, address?.absoluteString, changes,
            source.map { String(localized: .photosSourceAddress($0.absoluteString)) },
        ].compactMap(\.self).joined(separator: "\n")  // not displayed
    }
}

/// The question asked before photos are destroyed. Its words are made when it is asked: they
/// are still drawn while the question goes away, and by then the photos cannot be read.
struct PhotoDeletion {
    let photos: [Photo]
    let title: LocalizedStringResource
    let message: LocalizedStringResource

    /// Nil for no photos.
    init?(_ photos: [Photo]) {
        guard let first = photos.first else { return nil }
        self.photos = photos
        let isOnLog = photos.contains { $0.tasting != nil || $0.journalEntry != nil }
        if photos.count > 1 {
            title = .photosDeleteTitleSeveral(photos.count)
            message = isOnLog ? .photosDeleteMessageSeveralLogs : .photosDeleteMessageSeveral
            return
        }
        title = first.captionToShow.map { .photosDeleteTitleNamed($0) } ?? .photosDeleteTitle
        if let tasting = first.tasting {
            message = .photosDeleteMessageTasting(tasting.day.formatted(.long))
        } else if let entry = first.journalEntry {
            message = .photosDeleteMessageJournal(entry.day.formatted(.long))
        } else {
            message = .photosDeleteMessage
        }
    }
}
