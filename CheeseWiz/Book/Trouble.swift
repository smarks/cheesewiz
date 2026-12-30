import CheeseWizCore
import Foundation
import SwiftData

/// Something that went wrong with the open book. It is shown until it is dealt with.
struct Trouble: Identifiable, Error {
    enum Kind {
        /// The last change is in the book but not yet on disk.
        case saving
        /// The book could not be read again after a change.
        case reading
        /// The starter cheeses could not be added, and none of them was.
        case seeding
        /// A change was refused, and the book is as it was.
        case changing
    }

    let kind: Kind
    var error: any Error
    /// The same while the trouble lasts, and another when the reader has tried to end it
    /// and it came back. VoiceOver is told of each.
    let occurrence = UUID()

    var id: Kind { kind }

    var message: LocalizedStringResource {
        switch kind {
        case .saving: .troubleSaving
        case .reading: .troubleReading
        case .seeding: .troubleSeeding
        case .changing: .troubleChanging
        }
    }

    var reason: String { error.reasonInWords }
}

extension Error {
    /// Why something went wrong, as a sentence for the reader. The app's own errors come
    /// with none, nor does the one SwiftData gives for a store it cannot open.
    var reasonInWords: String {
        switch self {
        case let error as BookError: String(localized: error.reason)
        case is BundledFileError: String(localized: .reasonFileMissing)
        case let error as SwiftDataError where error == .loadIssueModelContainer:
            String(localized: .reasonStoreUnreadable)
        default: localizedDescription
        }
    }
}
