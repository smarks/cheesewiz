import Foundation

/// Finds where a region is, for the reader who adds one. The app asks Apple's map
/// service; a test stands in for it.
///
/// Both calls throw a `PlaceLookupError` when something went wrong. A search that was
/// canceled has nothing to report: it throws `CancellationError`, which is not a failure
/// and is not shown.
public protocol PlaceLookup: Sendable {
    /// Places whose names fit what has been typed so far, the likeliest first; none for
    /// text that shows nothing. Made to be called at every keystroke: a call cancels the
    /// one before it, so an older answer never arrives after a newer one.
    func suggestions(for typed: String) async throws -> [PlaceSuggestion]

    /// Where a suggestion is. The suggestion has to be one this lookup gave.
    func place(for suggestion: PlaceSuggestion) async throws -> FoundPlace
}

/// A place offered while the reader types.
public struct PlaceSuggestion: Identifiable, Hashable, Sendable {
    /// Such as Jura.
    public let title: String
    /// What tells it from others of its name, such as France. Empty when the title does.
    public let subtitle: String

    /// Two that read the same are the same to the reader.
    public var id: Self { self }

    /// Both on one line, as the starter regions are named: Jura, France.
    public var name: String {
        [title, subtitle].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    public init(title: String, subtitle: String) {
        self.title = title
        self.subtitle = subtitle
    }
}

/// A suggestion looked up: a name for the region, and the place `Book.setPlace` keeps.
public struct FoundPlace: Hashable, Sendable {
    public let name: String
    public let place: RegionPlace

    public init(name: String, place: RegionPlace) {
        self.name = name
        self.place = place
    }
}

public enum PlaceLookupError: Error, Hashable {
    /// The map service could not be reached.
    case offline
    /// The map service was asked too often, and wants a pause.
    case tooManyRequests
    /// The map service has no place for the suggestion.
    case notFound
    /// The map service was reached, and has trouble of its own.
    case noAnswer
    /// Anything else, in the words of the system.
    case failed(String)
}
