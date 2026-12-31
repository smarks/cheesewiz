import CheeseWizCore
import MapKit
import Testing

@testable import CheeseWiz

/// The lookup, with a stand-in for MapKit: no test reaches Apple's servers.
@MainActor
struct MapKitPlaceLookupTests {
    private let service = StandInMapService()
    private let lookup: MapKitPlaceLookup

    init() { lookup = MapKitPlaceLookup(service: service) }

    // MARK: Suggestions

    @Test func suggestionsComeInTheOrderOfTheAnswer() async throws {
        let answer = Task { try await lookup.suggestions(for: " Jura\n") }
        let search = try await service.search(number: 1)
        #expect(search.text == "Jura")
        search.answer([Completion("Jura", "France"), Completion("Jura", "Switzerland")])
        #expect(try await answer.value.map(\.name) == ["Jura, France", "Jura, Switzerland"])
    }

    @Test(arguments: ["", "  ", "\n"])
    func nothingTypedAsksNothing(typed: String) async throws {
        #expect(try await lookup.suggestions(for: typed).isEmpty)
        #expect(service.searches.isEmpty)
    }

    @Test func suggestionsThatReadTheSameAreGivenOnce() async throws {
        let first = Completion("Brie", "France")
        let answer = Task { try await lookup.suggestions(for: "Brie") }
        try await service.search(number: 1).answer([first, Completion("Brie", "France")])
        let suggestions = try await answer.value
        #expect(suggestions.map(\.name) == ["Brie, France"])

        _ = try await lookup.place(for: suggestions[0])
        #expect(service.lookedUp.map(ObjectIdentifier.init) == [ObjectIdentifier(first)])
    }

    // MARK: Searches that are out of date

    @Test func anOlderAnswerThatComesLastIsNotGiven() async throws {
        let older = Task { try await lookup.suggestions(for: "Sav") }
        let olderSearch = try await service.search(number: 1)
        let newer = Task { try await lookup.suggestions(for: "Savoie") }
        let newerSearch = try await service.search(number: 2)
        #expect(olderSearch.isCanceled)

        newerSearch.answer([Completion("Haute-Savoie", "France")])
        #expect(try await newer.value.map(\.name) == ["Haute-Savoie, France"])
        olderSearch.answer([Completion("Savannah", "GA, United States")])
        await #expect(throws: CancellationError.self) { try await older.value }
    }

    @Test func anOlderErrorIsNotGiven() async throws {
        let older = Task { try await lookup.suggestions(for: "Sav") }
        let olderSearch = try await service.search(number: 1)
        let newer = Task { try await lookup.suggestions(for: "Savoie") }
        let newerSearch = try await service.search(number: 2)

        olderSearch.fail(MKError(.serverFailure))
        await #expect(throws: CancellationError.self) { try await older.value }
        newerSearch.answer([])
        #expect(try await newer.value.isEmpty)
    }

    @Test func clearingTheTextEndsTheSearch() async throws {
        let older = Task { try await lookup.suggestions(for: "Sav") }
        let olderSearch = try await service.search(number: 1)
        #expect(try await lookup.suggestions(for: "").isEmpty)
        #expect(olderSearch.isCanceled)
        olderSearch.answer([Completion("Savannah", "GA, United States")])
        await #expect(throws: CancellationError.self) { try await older.value }
    }

    @Test func aCanceledSearchReportsNothing() async throws {
        let answered = Task { try await lookup.suggestions(for: "Brie") }
        let answeredSearch = try await service.search(number: 1)
        answered.cancel()
        answeredSearch.answer([Completion("Brie", "France")])
        await #expect(throws: CancellationError.self) { try await answered.value }

        let failed = Task { try await lookup.suggestions(for: "Brie") }
        let failedSearch = try await service.search(number: 2)
        failed.cancel()
        failedSearch.fail(MKError(.serverFailure))
        await #expect(throws: CancellationError.self) { try await failed.value }
    }

    @Test func aSearchCanceledBeforeItBeganDoesNotEndANewerOne() async throws {
        let newer = Task { try await lookup.suggestions(for: "Savoie") }
        let newerSearch = try await service.search(number: 1)
        let older = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await lookup.suggestions(for: "Sav")
        }
        await #expect(throws: CancellationError.self) { try await older.value }
        #expect(!newerSearch.isCanceled)
        newerSearch.answer([])
        #expect(try await newer.value.isEmpty)
    }

    @Test func aSearchThatFailsSaysWhy() async throws {
        let answer = Task { try await lookup.suggestions(for: "Brie") }
        try await service.search(number: 1).fail(MKError(.loadingThrottled))
        await #expect(throws: PlaceLookupError.tooManyRequests) { try await answer.value }
    }

    // MARK: The place of a suggestion

    @Test func aPlaceIsFoundByTheCompletionItsSuggestionCameFrom() async throws {
        let wanted = Completion("Roquefort", "France")
        let answer = Task { try await lookup.suggestions(for: "Roquefort") }
        try await service.search(number: 1).answer([Completion("Rochefort", "France"), wanted])
        let suggestions = try await answer.value

        // The rows of an earlier answer can still be chosen.
        let next = Task { try await lookup.suggestions(for: "Roquefort-") }
        try await service.search(number: 2).answer([])
        _ = try await next.value

        service.found = (
            CLLocationCoordinate2D(latitude: 10, longitude: 20),
            MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 10, longitude: 20),
                span: MKCoordinateSpan(latitudeDelta: 2, longitudeDelta: 1)
            )
        )
        let found = try await lookup.place(for: suggestions[1])
        #expect(service.lookedUp.map(ObjectIdentifier.init) == [ObjectIdentifier(wanted)])
        #expect(found.name == "Roquefort, France")
        #expect(found.place.latitude == 10)
        #expect(found.place.longitude == 20)
        // Two degrees of latitude are about 222 kilometers.
        #expect((220_000...225_000).contains(found.place.spanMeters))
    }

    @Test func aSuggestionTheLookupNeverGaveIsNotFound() async {
        await #expect(throws: PlaceLookupError.notFound) {
            try await lookup.place(for: PlaceSuggestion(title: "Brie", subtitle: "France"))
        }
        #expect(service.lookedUp.isEmpty)
    }

    @Test func anErrorOfThePlaceSaysWhy() async throws {
        let suggestion = try await suggestion()
        service.failure = MKError(.placemarkNotFound)
        await #expect(throws: PlaceLookupError.notFound) {
            try await lookup.place(for: suggestion)
        }
    }

    @Test func aPlaceOffTheGlobeIsNotFound() async throws {
        let suggestion = try await suggestion()
        service.found.point = kCLLocationCoordinate2DInvalid
        await #expect(throws: PlaceLookupError.notFound) {
            try await lookup.place(for: suggestion)
        }
    }

    @Test func aCanceledLookupOfAPlaceReportsNothing() async throws {
        let suggestion = try await suggestion()
        // MapKit answers a search that is canceled with an error of its own.
        service.failure = MKError(.unknown)
        let place = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await lookup.place(for: suggestion)
        }
        await #expect(throws: CancellationError.self) { try await place.value }
    }

    private func suggestion() async throws -> PlaceSuggestion {
        let answer = Task { try await lookup.suggestions(for: "Brie") }
        try await service.search(number: 1).answer([Completion("Brie", "France")])
        return try #require(try await answer.value.first)
    }
}

/// The two searches the app itself uses, with stand-ins for the objects of MapKit that
/// would ask Apple's servers.
@MainActor
struct AppleMapServiceTests {
    private let completer = StandInCompleter()

    @Test func aSearchGivesWhatItsCompleterFound() async throws {
        let search = CompleterSearch(for: "Brie", completer: completer)
        #expect(completer.asked == ["Brie"])
        completer.found = [Completion("Brie", "France")]
        completer.delegate?.completerDidUpdateResults?(completer)
        #expect(try await search.completions().map(\.title) == ["Brie"])
        #expect(completer.isCanceled, "it goes on answering for as long as it is let")
    }

    @Test func aSearchThatFailsThrowsItsError() async throws {
        let search = CompleterSearch(for: "Brie", completer: completer)
        completer.delegate?.completer?(completer, didFailWithError: MKError(.loadingThrottled))
        let error = await #expect(throws: MKError.self) { _ = try await search.completions() }
        #expect(error?.code == .loadingThrottled)
    }

    /// A completer that is canceled says nothing more, so the search has to end by itself.
    @Test func aSearchThatIsOutOfDateEnds() async throws {
        let search = CompleterSearch(for: "Sav", completer: completer)
        try await expectToEnd(search) { _ in search.cancel() }
        #expect(completer.isCanceled)
    }

    @Test func aSearchEndsWhenItsCallerGivesUp() async throws {
        let search = CompleterSearch(for: "Sav", completer: completer)
        try await expectToEnd(search) { $0.cancel() }
        #expect(completer.isCanceled)
    }

    @Test func anAnswerToASearchThatIsOutOfDateIsNotGiven() async {
        let search = CompleterSearch(for: "Sav", completer: completer)
        search.cancel()
        completer.found = [Completion("Savannah", "GA, United States")]
        completer.delegate?.completerDidUpdateResults?(completer)
        await #expect(throws: CancellationError.self) { _ = try await search.completions() }
    }

    /// Waits for the end, and not for the task: a search that never ends fails its test,
    /// and does not hang it.
    private func expectToEnd(
        _ search: CompleterSearch,
        after end: (Task<Void, Never>) -> Void
    ) async throws {
        var outcome: Result<[MKLocalSearchCompletion], any Error>?
        let waiting = Task {
            do {
                outcome = .success(try await search.completions())
            } catch {
                outcome = .failure(error)
            }
        }
        await Task.yield()
        #expect(outcome == nil)
        end(waiting)
        defer { waiting.cancel() }
        try await untilItHappens { outcome != nil }
        #expect(throws: CancellationError.self) { try outcome?.get() }
    }

    /// MapKit answers a search that is canceled, so this ends whenever MapKit is told.
    @Test(arguments: [true, false])
    func theLookupOfAPlaceIsCanceledWithItsCaller(hasBegun: Bool) async throws {
        let search = StandInPlaceSearch(request: MKLocalSearch.Request())
        var failure: (any Error)?
        let place = Task {
            do {
                _ = try await PlaceSearch(search).response()
            } catch {
                failure = error
            }
        }
        if hasBegun { try await untilItHappens { search.hasBegun } }
        place.cancel()
        try await untilItHappens { failure != nil }
        #expect((failure as? MKError)?.code == .unknown)
    }
}

// MARK: Stand-ins

/// Notes what it is asked, and asks nobody.
private final class StandInCompleter: MKLocalSearchCompleter {
    var found: [MKLocalSearchCompletion] = []
    private(set) var asked: [String] = []
    private(set) var isCanceled = false

    override var queryFragment: String {
        get { asked.last ?? "" }
        set { asked.append(newValue) }
    }
    override var results: [MKLocalSearchCompletion] { found }
    override func cancel() { isCanceled = true }
}

/// Answers only when it is canceled, with an error, as MapKit does.
private final class StandInPlaceSearch: MKLocalSearch {
    private var answer: (@MainActor (MKLocalSearch.Response?, (any Error)?) -> Void)?
    var hasBegun: Bool { answer != nil }

    override func start(
        completionHandler: @escaping @MainActor (MKLocalSearch.Response?, (any Error)?) -> Void
    ) {
        answer = completionHandler
    }

    override func cancel() {
        let answer = answer
        MainActor.assumeIsolated { answer?(nil, MKError(.unknown)) }
    }
}

@MainActor
private final class StandInMapService: MapService {
    private(set) var searches: [StandInSearch] = []
    private(set) var lookedUp: [MKLocalSearchCompletion] = []
    var failure: (any Error)?
    var found = (
        point: CLLocationCoordinate2D(latitude: 48.8, longitude: 3.1),
        box: MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 48.8, longitude: 3.1),
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)
        )
    )

    func search(for text: String) -> any SuggestionSearch {
        let search = StandInSearch(text: text)
        searches.append(search)
        return search
    }

    func place(
        of completion: MKLocalSearchCompletion
    ) async throws -> (point: CLLocationCoordinate2D, box: MKCoordinateRegion) {
        lookedUp.append(completion)
        if let failure { throw failure }
        return found
    }

    /// The search of this number, from 1, once it waits for its answer.
    func search(number: Int) async throws -> StandInSearch {
        try await untilItHappens { searches.count >= number && searches[number - 1].isWaiting }
        return searches[number - 1]
    }
}

/// Answers when a test says so, and after it was canceled too: MapKit makes no promise.
@MainActor
private final class StandInSearch: SuggestionSearch {
    let text: String
    private(set) var isCanceled = false
    private(set) var isWaiting = false
    private var outcome: Result<[MKLocalSearchCompletion], any Error>?

    init(text: String) { self.text = text }

    func completions() async throws -> [MKLocalSearchCompletion] {
        isWaiting = true
        try await untilItHappens { outcome != nil }
        return try #require(outcome).get()
    }

    func cancel() { isCanceled = true }

    func answer(_ completions: [MKLocalSearchCompletion]) { outcome = .success(completions) }

    func fail(_ error: any Error) { outcome = .failure(error) }
}

/// Waits whether or not its task is canceled, and gives up after a while: a lookup that
/// asks what it should not fails its test, and does not hang it.
@MainActor
private func untilItHappens(_ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(60)
    while !condition() {
        // One more look after the limit, because a machine with few cores can be that late.
        guard ContinuousClock.now < deadline else {
            try #require(condition(), "nothing happened")
            return
        }
        await Task.yield()
    }
}

/// MapKit makes its completions itself, and gives them no initializer.
private final class Completion: MKLocalSearchCompletion {
    private let words: (title: String, subtitle: String)

    init(_ title: String, _ subtitle: String) {
        words = (title, subtitle)
        super.init()
    }

    override var title: String { words.title }
    override var subtitle: String { words.subtitle }
}
