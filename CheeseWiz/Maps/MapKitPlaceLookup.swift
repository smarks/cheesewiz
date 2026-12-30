import CheeseWizCore
import MapKit

/// The lookup the app uses: Apple's map service, which is sent what the reader types and
/// nothing else.
@MainActor
final class MapKitPlaceLookup: PlaceLookup {
    private let service: any MapService
    /// The search whose answer is wanted. Any other is out of date.
    private var latest: (any SuggestionSearch)?
    /// MapKit finds a suggestion again only by the completion it came from: looked up by
    /// its words, Roquefort in France is found to be Rochefort. All are kept, since the
    /// reader can choose a row at the moment a newer answer replaces it.
    private var completions: [PlaceSuggestion: MKLocalSearchCompletion] = [:]

    init(service: any MapService = AppleMapService()) {
        self.service = service
    }

    func suggestions(for typed: String) async throws -> [PlaceSuggestion] {
        // First, so that a search canceled before it began does not end a newer one.
        try Task.checkCancellation()
        latest?.cancel()
        latest = nil
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        // MapKit does not answer a search for nothing.
        guard !text.isEmpty else { return [] }

        let search = service.search(for: text)
        latest = search
        let found: [MKLocalSearchCompletion]
        do {
            found = try await search.completions()
        } catch {
            try requireWanted(search)
            throw PlaceLookupError(error)
        }
        try requireWanted(search)

        var suggestions: [PlaceSuggestion] = []
        for completion in found {
            let suggestion = PlaceSuggestion(
                title: completion.title,
                subtitle: completion.subtitle
            )
            // Of two that read the same the first is the likelier.
            guard !suggestions.contains(suggestion) else { continue }
            suggestions.append(suggestion)
            completions[suggestion] = completion
        }
        return suggestions
    }

    func place(for suggestion: PlaceSuggestion) async throws -> FoundPlace {
        guard let completion = completions[suggestion] else { throw PlaceLookupError.notFound }
        do {
            let found = try await service.place(of: completion)
            try Task.checkCancellation()
            let place = try RegionPlace(
                latitude: found.point.latitude,
                longitude: found.point.longitude,
                holding: MapFrame(found.box)
            )
            return FoundPlace(name: suggestion.name, place: place)
        } catch {
            try Task.checkCancellation()
            throw PlaceLookupError(error)
        }
    }

    /// Whatever a search says after a newer one began, or after its caller gave up, is
    /// kept from the caller: an answer and an error alike.
    private func requireWanted(_ search: any SuggestionSearch) throws {
        guard latest === search, !Task.isCancelled else { throw CancellationError() }
    }
}

// MARK: What is asked of MapKit

/// The two things the lookup asks of MapKit. A test stands in for them, so that no test
/// reaches Apple's servers.
@MainActor
protocol MapService {
    func search(for text: String) -> any SuggestionSearch
    /// The point MapKit gives a place, and the box it lies in.
    func place(
        of completion: MKLocalSearchCompletion
    ) async throws -> (point: CLLocationCoordinate2D, box: MKCoordinateRegion)
}

/// One search, for one text.
@MainActor
protocol SuggestionSearch: AnyObject {
    func completions() async throws -> [MKLocalSearchCompletion]
    func cancel()
}

struct AppleMapService: MapService {
    func search(for text: String) -> any SuggestionSearch {
        CompleterSearch(for: text)
    }

    func place(
        of completion: MKLocalSearchCompletion
    ) async throws -> (point: CLLocationCoordinate2D, box: MKCoordinateRegion) {
        let request = MKLocalSearch.Request(completion: completion)
        let response = try await PlaceSearch(MKLocalSearch(request: request)).response()
        guard let item = response.mapItems.first else { throw PlaceLookupError.notFound }
        return (item.placemark.coordinate, response.boundingRegion)
    }
}

/// The lookup of one place, which ends when its caller gives up: MapKit then answers with
/// an error.
@MainActor
final class PlaceSearch {
    private let search: MKLocalSearch

    init(_ search: MKLocalSearch) { self.search = search }

    func response() async throws -> MKLocalSearch.Response {
        try await withTaskCancellationHandler {
            try await search.start()
        } onCancel: {
            // A task is canceled from any thread, and a search belongs to this one.
            Task { @MainActor in search.cancel() }
        }
    }
}

/// A completer of its own for each search. One completer for them all would not say which
/// text an answer is for.
final class CompleterSearch: NSObject, SuggestionSearch, MKLocalSearchCompleterDelegate {
    private let completer: MKLocalSearchCompleter
    /// Ends without an answer when the search is canceled, and when its caller is: a
    /// canceled completer says nothing.
    private let answer = AsyncThrowingStream.makeStream(of: Void.self)

    /// The completer is handed in for the tests, whose own asks nobody.
    init(for text: String, completer: MKLocalSearchCompleter = MKLocalSearchCompleter()) {
        self.completer = completer
        super.init()
        completer.delegate = self
        // Regions are countries, their parts, towns, and mountains and valleys. Left in,
        // streets and shops named for a region crowd it out.
        completer.resultTypes = [.address, .physicalFeature]
        completer.addressFilter = MKAddressFilter(
            including: [.country, .administrativeArea, .subAdministrativeArea, .locality]
        )
        completer.queryFragment = text
    }

    func completions() async throws -> [MKLocalSearchCompletion] {
        defer { completer.cancel() }
        for try await _ in answer.stream { return completer.results }
        throw CancellationError()
    }

    func cancel() {
        completer.cancel()
        answer.continuation.finish()
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        answer.continuation.yield()
    }

    nonisolated func completer(
        _ completer: MKLocalSearchCompleter,
        didFailWithError error: any Error
    ) {
        answer.continuation.finish(throwing: error)
    }
}

extension PlaceLookupError {
    /// Why the lookup failed, for the reader.
    var reason: LocalizedStringResource {
        switch self {
        case .offline: .lookupOffline
        case .tooManyRequests: .lookupTooManyRequests
        case .notFound: .lookupNotFound
        case .noAnswer: .lookupNoAnswer
        case .failed(let sentence): .lookupFailed(sentence)
        }
    }

    /// What an error met during a lookup means.
    init(_ error: any Error) {
        switch error {
        case let error as PlaceLookupError: self = error
        // The place is off the globe or has no size, so there is none to pin.
        case BookError.placeOutOfRange: self = .notFound
        case MKError.placemarkNotFound: self = .notFound
        case MKError.loadingThrottled: self = .tooManyRequests
        case _ where Self.isForWantOfAConnection(error): self = .offline
        // The words MapKit has for its other errors are a domain and a number.
        case is MKError: self = .noAnswer
        default: self = .failed(error.localizedDescription)
        }
    }

    /// MapKit wraps the error of the connection in one of its own.
    private static func isForWantOfAConnection(_ error: any Error) -> Bool {
        switch error {
        case URLError.notConnectedToInternet, URLError.networkConnectionLost,
            URLError.dataNotAllowed, URLError.internationalRoamingOff, URLError.timedOut,
            URLError.cannotFindHost, URLError.cannotConnectToHost:
            true
        default:
            (error as NSError).underlyingErrors.contains(where: isForWantOfAConnection)
        }
    }
}
