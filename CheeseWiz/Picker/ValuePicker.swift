import CheeseWizCore
import Observation

/// An open picker: the values of one kind, narrowed by what the reader types, and the ticks
/// of one cheese. Every choice is in the book at once.
@MainActor
@Observable
final class ValuePicker: Identifiable {
    enum Row: Hashable {
        case value(AttributeValue)
        /// Adds the text as it was typed.
        case add(String)
        /// Adds a region with the place the map has for it.
        case place(PlaceSuggestion)
    }

    /// What the map service said of the text.
    enum MapAnswer: Equatable {
        case suggestions([PlaceSuggestion])
        case problem(PlaceLookupError)
    }

    /// A region added without a pin, because its place could not be found.
    struct Unplaced {
        let name: String
        let error: PlaceLookupError
    }

    /// Where Return is aimed.
    private enum Aim: Equatable {
        /// At the row that is the very name typed.
        case typing
        /// At the row the arrows have reached.
        case row(Row)
        case nothing
    }

    let book: OpenBook
    let cheese: Cheese
    let kind: AttributeKind
    var typed = "" {
        didSet { if typed != oldValue { aim = .typing } }
    }
    /// Suggestions chosen whose places are on their way.
    private(set) var awaitedPlaces: Set<PlaceSuggestion> = []
    private(set) var unplaced: [Unplaced] = []
    private var latestAnswer: (text: String, answer: MapAnswer)?
    private var aim = Aim.typing
    @ObservationIgnored private let lookup: any PlaceLookup

    init(book: OpenBook, cheese: Cheese, kind: AttributeKind, lookup: any PlaceLookup) {
        self.book = book
        self.cheese = cheese
        self.kind = kind
        self.lookup = lookup
    }

    // MARK: What it shows

    var ticked: Set<AttributeValue> {
        Set(book.snapshot.values(tickedOn: cheese))
    }

    /// The values that hold the text, then the regions of the book that the map suggests
    /// for it, then the text itself, then the places that no region of the book has.
    var rows: [Row] {
        var values = book.snapshot.values(ofKind: kind, matching: typed)
        var places: [Row] = []
        for suggestion in suggestions {
            let region = book.snapshot.value(ofKind: kind, named: suggestion.name)
            if let region, !values.contains(region) { values.append(region) }
            if region?.place == nil { places.append(.place(suggestion)) }
        }
        return values.map(Row.value) + (nameToAdd.map { [.add($0)] } ?? []) + places
    }

    /// Why the text cannot be a name.
    var problem: BookError? {
        typed.isEmpty ? nil : book.snapshot.problem(withName: typed)
    }

    /// Whether the text is one to ask the map about.
    var asksMap: Bool {
        kind.geocodes && !typed.isEmpty && problem == nil
    }

    /// Nil until the map service has answered for the text as it stands.
    var mapAnswer: MapAnswer? {
        latestAnswer?.text == typed ? latestAnswer?.answer : nil
    }

    private var suggestions: [PlaceSuggestion] {
        if case .suggestions(let suggestions) = mapAnswer { suggestions } else { [] }
    }

    /// Nil when the book or the map has the name.
    private var nameToAdd: String? {
        guard placeOfThatName == nil, book.snapshot.value(ofKind: kind, named: typed) == nil
        else { return nil }
        return TypedName(showing: typed)?.text
    }

    /// The place of the map whose name is the one typed.
    private var placeOfThatName: PlaceSuggestion? {
        guard let name = TypedName(showing: typed) else { return nil }
        return suggestions.first { TypedName(showing: $0.name)?.folded == name.folded }
    }

    // MARK: Choosing

    /// Ticks or unticks a value, or adds what the row stands for and ticks it. Return then
    /// chooses nothing more until the reader types or takes the arrows.
    func choose(_ row: Row) {
        aim = .nothing
        switch row {
        case .value(let value):
            let isTicked = ticked.contains(value)
            book.change { book in
                if isTicked {
                    try book.untick(value, on: cheese)
                } else {
                    try book.tick(value, on: cheese)
                }
            }
        case .add(let name): add(name)
        case .place(let suggestion): add(suggestion)
        }
    }

    @discardableResult
    private func add(_ name: String) -> AttributeValue? {
        book.change { book in
            let value = try book.value(ofKind: kind, named: name)
            try book.tick(value, on: cheese)
            return value
        }
    }

    /// Adds a region at once. Its pin comes with the map's answer, even if the picker is
    /// closed by then.
    private func add(_ suggestion: PlaceSuggestion) {
        guard !awaitedPlaces.contains(suggestion), let region = add(suggestion.name)
        else { return }
        unplaced.removeAll { $0.name == suggestion.name }
        awaitedPlaces.insert(suggestion)
        Task {
            await findPlace(of: region, from: suggestion)
            awaitedPlaces.remove(suggestion)
        }
    }

    /// Sets the pin, or has the picker say why there is none. The region may have left the
    /// book meanwhile, and the answer is then dropped. It keeps its pin if only the cheese
    /// has, since other cheeses can be from there.
    private func findPlace(of region: AttributeValue, from suggestion: PlaceSuggestion) async {
        do {
            let place = try await lookup.place(for: suggestion).place
            if isInBook(region) { book.change { try $0.setPlace(place, of: region) } }
        } catch {
            guard isInBook(region) else { return }
            unplaced.append(Unplaced(name: suggestion.name, error: PlaceLookupError(error)))
        }
    }

    private func isInBook(_ region: AttributeValue) -> Bool {
        book.snapshot.values(ofKind: kind).contains(region)
    }

    // MARK: The map

    /// Asks the map about the text as it stands. An answer that comes after the text has
    /// changed is dropped.
    func askMap() async {
        guard asksMap else { return }
        let asked = typed
        let answer: MapAnswer
        do {
            let suggestions = try await lookup.suggestions(for: asked)
            answer = suggestions.isEmpty ? .problem(.notFound) : .suggestions(suggestions)
        } catch is CancellationError {
            return
        } catch {
            answer = .problem(PlaceLookupError(error))
        }
        if asked == typed { latestAnswer = (asked, answer) }
    }

    // MARK: The keys

    /// The row that Return chooses: one of the very name typed, the row that adds it when
    /// nothing stands above that, or the row the arrows have reached.
    var highlighted: Row? {
        switch aim {
        case .nothing: return nil
        case .row(let row): return rows.contains(row) ? row : nil
        case .typing:
            if let value = book.snapshot.value(ofKind: kind, named: typed) {
                return ticked.contains(value) ? nil : .value(value)
            }
            if let placeOfThatName { return .place(placeOfThatName) }
            guard case .add(let name) = rows.first else { return nil }
            return .add(name)
        }
    }

    /// Whether the arrows have reached a row and go on from there.
    var isAtReachedRow: Bool {
        if case .row = aim { true } else { false }
    }

    func moveHighlight(_ step: Int) {
        let rows = rows
        guard let last = rows.indices.last else { return }
        let current = highlighted.flatMap(rows.firstIndex(of:))
        let next = current.map { min(max($0 + step, 0), last) } ?? (step > 0 ? 0 : last)
        aim = .row(rows[next])
    }

    func chooseHighlighted() {
        guard let row = highlighted else { return }
        let aim = aim
        choose(row)
        // The arrows go on from the row they have reached.
        if aim == .row(row) { self.aim = aim }
    }
}
