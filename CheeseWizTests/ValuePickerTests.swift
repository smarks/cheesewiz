import CheeseWizCore
import Testing

@testable import CheeseWiz

@MainActor
struct ValuePickerTests {
    private let test: TestOpenBook
    private let cheese: Cheese
    private let lookup = StandInLookup()

    init() throws {
        test = try TestOpenBook(cheeses: "Brie", "Comté")
        cheese = try #require(test.book.lastPage)
    }

    private func picker(of key: String) throws -> ValuePicker {
        let kind = try #require(test.book.kinds.kind(forKey: key))
        return ValuePicker(book: test.book, cheese: cheese, kind: kind, lookup: lookup)
    }

    /// Puts values in the book that no cheese has.
    @discardableResult
    private func addValues(_ names: String..., ofKind key: String) throws -> [AttributeValue] {
        let kind = try #require(test.book.kinds.kind(forKey: key))
        return try #require(
            test.book.change { book in try names.map { try book.value(ofKind: kind, named: $0) } }
        )
    }

    /// The names ticked on Brie when the book is next opened.
    private func namesAfterReopening(_ key: String) throws -> [String] {
        let reopened = try test.reopened()
        let brie = try #require(reopened.snapshot.cheeses.first)
        return CheeseValues(of: brie, in: reopened).rows.first { $0.kind.key == key }?.names ?? []
    }

    // MARK: Ticks

    @Test func aTickAndAnUntickAreKept() throws {
        let milks = try addValues("Cow", "Goat", "Sheep", ofKind: "milk")
        let picker = try picker(of: "milk")
        #expect(picker.rows == milks.map(ValuePicker.Row.value))
        picker.choose(.value(milks[0]))
        picker.choose(.value(milks[2]))
        #expect(picker.ticked == [milks[0], milks[2]])
        #expect(try namesAfterReopening("milk") == ["Cow", "Sheep"])

        picker.choose(.value(milks[0]))
        #expect(picker.ticked == [milks[2]])
        #expect(try namesAfterReopening("milk") == ["Sheep"])
    }

    // MARK: The Add row

    @Test func addIsOfferedOnlyWhenNothingMatchesExactly() throws {
        let values = try addValues("Crème", "Crème fraîche", ofKind: "category")
        let picker = try picker(of: "category")
        #expect(picker.rows == values.map(ValuePicker.Row.value))
        for typed in ["Crème", "creme", " CREME "] {
            picker.typed = typed
            #expect(picker.rows == values.map(ValuePicker.Row.value))
        }
        picker.typed = " cre "
        #expect(picker.rows == values.map(ValuePicker.Row.value) + [.add("cre")])
        picker.typed = "Yak"
        #expect(picker.rows == [.add("Yak")])
    }

    @Test func addMakesTheValueAndTicksIt() throws {
        let picker = try picker(of: "milk")
        picker.typed = "Yak"
        picker.choose(.add("Yak"))
        #expect(picker.rows == picker.ticked.map(ValuePicker.Row.value))
        #expect(try namesAfterReopening("milk") == ["Yak"])
    }

    @Test(arguments: ["  ", "\u{200B}"])
    func aNameThatShowsNothingIsRefused(typed: String) throws {
        let cow = try addValues("Cow", ofKind: "milk")
        let picker = try picker(of: "milk")
        #expect(picker.problem == nil)
        picker.typed = typed
        #expect(picker.problem == .emptyName)
        #expect(picker.rows == cow.map(ValuePicker.Row.value))
    }

    // MARK: Regions

    private let jura = PlaceSuggestion(title: "Jura", subtitle: "France")

    /// Has the map find the Jura.
    private func putJuraOnTheMap() throws -> RegionPlace {
        let place = try RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 90_000)
        lookup.places[jura] = FoundPlace(name: jura.name, place: place)
        return place
    }

    /// A picker of regions in which the map has suggested the Jura for this text.
    private func pickerOffering(for typed: String) async throws -> ValuePicker {
        let picker = try picker(of: "region")
        picker.typed = typed
        lookup.answers[typed] = .success([jura])
        await picker.askMap()
        return picker
    }

    @Test func aRegionAddedWithAMatchHasItsPlace() async throws {
        let place = try putJuraOnTheMap()
        let picker = try await pickerOffering(for: "Jur")
        #expect(picker.rows == [.add("Jur"), .place(jura)])

        picker.choose(.place(jura))
        try await wait { picker.awaitedPlaces.isEmpty }
        let region = try #require(picker.ticked.first)
        #expect(region.name == "Jura, France")
        #expect(region.place == place)
        // It is one of the book's own now.
        #expect(picker.rows == [.value(region), .add("Jur")])
        #expect(picker.unplaced.isEmpty)
        #expect(try namesAfterReopening("region") == ["Jura, France"])
        let reopened = try test.reopened()
        #expect(reopened.snapshot.values(ofKind: picker.kind).map(\.place) == [place])
    }

    /// The app may be ended before the map answers.
    @Test func aChosenPlaceIsInTheBookBeforeItsPinComes() async throws {
        let place = try putJuraOnTheMap()
        let picker = try await pickerOffering(for: "Jur")
        lookup.holdsPlaces = true
        picker.choose(.place(jura))
        #expect(try namesAfterReopening("region") == ["Jura, France"])
        #expect(picker.ticked.map(\.place) == [nil])

        // Chosen again meanwhile, it is not asked for again.
        try await wait { lookup.isHolding }
        picker.choose(.place(jura))
        lookup.release()
        try await wait { picker.awaitedPlaces.isEmpty }
        #expect(lookup.placesAsked == [jura])
        #expect(picker.ticked.map(\.place) == [place])
    }

    enum Gone: CaseIterable { case cheese, region }

    /// The region is the book's, and the next cheese may be from there.
    @Test(arguments: Gone.allCases)
    func aPinIsKeptWithoutItsCheeseAndDroppedWithoutItsRegion(gone: Gone) async throws {
        let place = try putJuraOnTheMap()
        let picker = try await pickerOffering(for: "Jur")
        lookup.holdsPlaces = true
        picker.choose(.place(jura))
        try await wait { lookup.isHolding }
        let region = try #require(picker.ticked.first)
        switch gone {
        case .cheese: test.book.delete(cheese)
        case .region: test.book.change { try $0.delete(region) }
        }
        lookup.release()
        try await wait { picker.awaitedPlaces.isEmpty }
        #expect(test.book.troubles.isEmpty)
        #expect(!test.book.hasUnsavedEdits)
        // Held, because its records cannot be read once it is gone.
        let reopened = try test.reopened()
        let pins = reopened.snapshot.values(ofKind: picker.kind).map(\.place)
        #expect(pins == (gone == .cheese ? [place] : []))
    }

    @Test func aRegionAddedAsTypedHasNoPlace() async throws {
        let picker = try picker(of: "region")
        picker.typed = "The hills"
        lookup.answers["The hills"] = .success([])
        await picker.askMap()
        #expect(picker.mapAnswer == .problem(.notFound))
        #expect(picker.rows == [.add("The hills")])
        picker.choose(.add("The hills"))
        #expect(picker.ticked.map(\.name) == ["The hills"])
        #expect(picker.ticked.map(\.place) == [nil])
    }

    /// Pressed again, the suggestion gives the region its place.
    @Test func aRegionWhosePlaceIsNotFoundIsAddedAndThePickerSaysWhy() async throws {
        let coast = PlaceSuggestion(title: "Jurassic Coast", subtitle: "England")
        let picker = try await pickerOffering(for: "Jura")
        for suggestion in [jura, coast] {
            picker.choose(.place(suggestion))
            try await wait { picker.awaitedPlaces.isEmpty }
        }
        #expect(Set(picker.ticked.map(\.name)) == ["Jura, France", "Jurassic Coast, England"])
        #expect(picker.ticked.map(\.place) == [nil, nil])
        #expect(picker.unplaced.map(\.name) == ["Jura, France", "Jurassic Coast, England"])
        #expect(picker.unplaced.map(\.error) == [.notFound, .notFound])
        #expect(picker.rows.contains(.place(jura)))

        let place = try putJuraOnTheMap()
        picker.choose(.place(jura))
        try await wait { picker.awaitedPlaces.isEmpty }
        #expect(picker.ticked.first { $0.name == "Jura, France" }?.place == place)
        #expect(picker.unplaced.map(\.name) == ["Jurassic Coast, England"])
    }

    @Test(arguments: [PlaceLookupError.offline, .tooManyRequests, .failed("No.")])
    func aFailedLookupIsSaidAndStopsNoAdding(error: PlaceLookupError) async throws {
        let picker = try picker(of: "region")
        picker.typed = "Jura"
        lookup.answers["Jura"] = .failure(error)
        await picker.askMap()
        #expect(picker.mapAnswer == .problem(error))
        #expect(picker.rows == [.add("Jura")])
    }

    @Test func aRegionTheBookHasIsNotOfferedAsAPlace() async throws {
        let region = try addValues("Jura, France", ofKind: "region")[0]
        let place = try putJuraOnTheMap()
        test.book.change { try $0.setPlace(place, of: region) }
        // The name does not hold these words, so only the map leads to it.
        let picker = try await pickerOffering(for: "France Jura")
        #expect(picker.rows == [.value(region), .add("France Jura")])
    }

    /// The name typed in full, in other letters, would be a second region without a pin.
    @Test func thePlaceOfTheVeryNameStandsInForTheAddRow() async throws {
        let place = try putJuraOnTheMap()
        let picker = try await pickerOffering(for: "jura, FRANCE ")
        #expect(picker.rows == [.place(jura)])
        #expect(picker.highlighted == .place(jura))
        picker.chooseHighlighted()
        try await wait { picker.awaitedPlaces.isEmpty }
        #expect(picker.ticked.map(\.name) == ["Jura, France"])
        #expect(picker.ticked.map(\.place) == [place])
    }

    /// The first answer arrives after the second.
    @Test func anOlderLookupNeverReplacesANewer() async throws {
        let new = PlaceSuggestion(title: "Jurassic Coast", subtitle: "England")
        let picker = try picker(of: "region")
        picker.typed = "Jur"
        lookup.held = "Jur"
        lookup.answers = ["Jur": .success([jura]), "Juras": .success([new])]
        let older = Task { await picker.askMap() }
        try await wait { lookup.isHolding }
        picker.typed = "Juras"
        await picker.askMap()
        #expect(picker.mapAnswer == .suggestions([new]))
        lookup.release()
        await older.value
        #expect(picker.mapAnswer == .suggestions([new]))
    }

    @Test func theAnswerForOneTextIsNotShownForAnother() async throws {
        let picker = try await pickerOffering(for: "Jur")
        picker.typed = "Norm"
        #expect(picker.mapAnswer == nil)
        #expect(picker.rows == [.add("Norm")])
    }

    @Test func aCanceledLookupSaysNothing() async throws {
        let picker = try picker(of: "region")
        picker.typed = "Jura"
        lookup.answers["Jura"] = .failure(CancellationError())
        await picker.askMap()
        #expect(picker.mapAnswer == nil)
    }

    @Test func onlyRegionsAreLookedUp() async throws {
        let picker = try picker(of: "milk")
        picker.typed = "Yak"
        await picker.askMap()
        #expect(lookup.asked.isEmpty)
        #expect(picker.mapAnswer == nil)
    }

    // MARK: The keys

    @Test func returnTicksAnExactNameOnceAndNeverUnticksIt() throws {
        let milks = try addValues("Buffalo", "Cow", ofKind: "milk")
        let picker = try picker(of: "milk")
        #expect(picker.highlighted == nil)
        picker.chooseHighlighted()
        #expect(picker.ticked.isEmpty)

        picker.typed = "cow"
        #expect(picker.highlighted == .value(milks[1]))
        picker.chooseHighlighted()
        picker.chooseHighlighted()
        #expect(picker.ticked == [milks[1]])
        // Typed anew, it is on the cheese already.
        picker.typed = "co"
        picker.typed = "cow"
        picker.chooseHighlighted()
        #expect(picker.ticked == [milks[1]])
    }

    @Test func returnChoosesNothingWhileNamesOnlyHoldTheText() throws {
        try addValues("Buffalo", "Cow", ofKind: "milk")
        let picker = try picker(of: "milk")
        picker.typed = "o"
        #expect(picker.highlighted == nil)
        picker.chooseHighlighted()
        #expect(picker.ticked.isEmpty)
        #expect(test.book.snapshot.values(ofKind: picker.kind).map(\.name) == ["Buffalo", "Cow"])
    }

    @Test func returnAddsWhatTheListLacks() throws {
        try addValues("Cow", ofKind: "milk")
        let picker = try picker(of: "milk")
        picker.typed = "Yak"
        #expect(picker.highlighted == .add("Yak"))
        picker.chooseHighlighted()
        #expect(picker.ticked.map(\.name) == ["Yak"])
    }

    @Test func returnAfterARowIsPressedChoosesNothingMore() async throws {
        let values = try addValues("Goat", "Sheep", ofKind: "milk")
        let milks = try picker(of: "milk")
        milks.typed = "she"
        milks.choose(.value(values[1]))
        milks.chooseHighlighted()
        #expect(milks.ticked == [values[1]])
        #expect(test.book.snapshot.values(ofKind: milks.kind) == values)
        // Taken off again by the second press.
        milks.typed = "goat"
        milks.choose(.value(values[0]))
        milks.choose(.value(values[0]))
        milks.chooseHighlighted()
        #expect(milks.ticked == [values[1]])

        _ = try putJuraOnTheMap()
        let regions = try await pickerOffering(for: "Jur")
        regions.choose(.place(jura))
        regions.chooseHighlighted()
        try await wait { regions.awaitedPlaces.isEmpty }
        #expect(try namesAfterReopening("region") == ["Jura, France"])
    }

    @Test func theArrowKeysReachEveryRowAndReturnTicksAndUnticksThere() throws {
        let milks = try addValues("Buffalo", "Cow", "Goat", ofKind: "milk")
        let picker = try picker(of: "milk")
        picker.moveHighlight(1)
        #expect(picker.highlighted == .value(milks[0]))
        picker.moveHighlight(-1)
        #expect(picker.highlighted == .value(milks[0]))
        for _ in 0..<5 { picker.moveHighlight(1) }
        #expect(picker.highlighted == .value(milks[2]))
        picker.chooseHighlighted()
        #expect(picker.ticked == [milks[2]])
        picker.chooseHighlighted()
        #expect(picker.ticked.isEmpty)
    }

    /// Suggestions come later, and one must not slip under a Return meant for the text.
    @Test func aPlaceOfAnotherNameIsHighlightedOnlyByTheArrowKeys() async throws {
        let picker = try await pickerOffering(for: "Jura")
        #expect(picker.highlighted == .add("Jura"))
        picker.moveHighlight(1)
        #expect(picker.highlighted == .place(jura))
    }
}

/// A map service that answers what a test tells it to.
@MainActor
final class StandInLookup: PlaceLookup {
    var answers: [String: Result<[PlaceSuggestion], any Error>] = [:]
    /// Any other suggestion is not found.
    var places: [PlaceSuggestion: FoundPlace] = [:]
    /// The text whose answer waits for `release`.
    var held: String?
    /// Whether places wait for `release` too.
    var holdsPlaces = false
    private(set) var asked: [String] = []
    private(set) var placesAsked: [PlaceSuggestion] = []
    private var waiting: [CheckedContinuation<Void, Never>] = []

    var isHolding: Bool { !waiting.isEmpty }

    func release() {
        for one in waiting { one.resume() }
        waiting = []
    }

    func suggestions(for typed: String) async throws -> [PlaceSuggestion] {
        asked.append(typed)
        if typed == held { await withCheckedContinuation { waiting.append($0) } }
        return try answers[typed]?.get() ?? []
    }

    func place(for suggestion: PlaceSuggestion) async throws -> FoundPlace {
        placesAsked.append(suggestion)
        if holdsPlaces { await withCheckedContinuation { waiting.append($0) } }
        guard let place = places[suggestion] else { throw PlaceLookupError.notFound }
        return place
    }
}
