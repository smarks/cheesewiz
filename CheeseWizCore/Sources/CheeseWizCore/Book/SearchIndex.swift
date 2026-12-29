import Foundation
import SwiftData

/// Where a search found a word.
public enum SearchMatch: Hashable {
    case name
    /// An attribute value or a tag the page shows.
    case attribute(AttributeValue)
    case description
    /// The name or the text of a recipe linked to the cheese.
    case recipe(Recipe)
    case tasting(Tasting)
    case journalEntry(JournalEntry)

    /// The design's order of places: names first, then attributes and tags, the
    /// description, recipes, and last the logs.
    var tier: Int {
        switch self {
        case .name: 0
        case .attribute: 1
        case .description: 2
        case .recipe: 3
        case .tasting, .journalEntry: 4
        }
    }
}

/// One row of search results.
public struct SearchResult {
    public let cheese: Cheese
    /// Where each word of the query was found, at its first place in the design's order,
    /// each place once, best first. The row's "matched:" line reads from here.
    public let matches: [SearchMatch]
}

/// Everything search reads, folded once, so that each keystroke only compares text.
/// Make it when the search field is first typed into, from a snapshot of the book as it
/// is then, and again after any change to the book.
public struct SearchIndex {
    private struct Page {
        let cheese: Cheese
        /// Every place a word can be found, in the design's order, which is the order
        /// they are tried in. The name is first.
        let places: [(match: SearchMatch, text: FoldedText)]
    }

    /// What a row is ranked by, the lower the better: the best place any word was found
    /// in, then the worst place needed to find them all, then how well the name fits the
    /// query, then page order.
    private struct Rank: Comparable {
        let bestTier: Int
        let worstTier: Int
        let nameFit: FoldedText.Fit
        let page: Int

        static func < (left: Rank, right: Rank) -> Bool {
            (left.bestTier, left.worstTier, left.nameFit, left.page)
                < (right.bestTier, right.worstTier, right.nameFit, right.page)
        }
    }

    /// In page order.
    private let pages: [Page]
    /// The pages are records, which cannot be read once their container is gone, and
    /// an index is kept while the reader types, perhaps past the snapshot it was made of.
    private let container: ModelContainer

    public init(_ snapshot: BookSnapshot) throws {
        let context = snapshot.context
        container = context.container
        var recipeTexts: [ObjectIdentifier: FoldedText] = [:]
        for recipe in snapshot.recipes {
            let text = [recipe.name, recipe.ingredients, recipe.steps].joined(separator: "\n")
            recipeTexts[ObjectIdentifier(recipe)] = FoldedText(folding: text)
        }
        var valueTexts: [ObjectIdentifier: FoldedText] = [:]
        let tastings = try Self.logs(Tasting.self, in: context, on: \.cheese, dated: \.date)
        let entries = try Self.logs(JournalEntry.self, in: context, on: \.cheese, dated: \.date)

        pages = snapshot.cheeses.map { cheese in
            var places: [(SearchMatch, FoldedText)] = [(.name, FoldedText(folding: cheese.name))]
            for entry in snapshot.entries(tickedOn: cheese) {
                let key = ObjectIdentifier(entry.value)
                let text = valueTexts[key] ?? FoldedText(folded: entry.foldedName)
                valueTexts[key] = text
                places.append((.attribute(entry.value), text))
            }
            places.append((.description, FoldedText(folding: cheese.about)))
            for recipe in snapshot.recipes(of: cheese) {
                if let text = recipeTexts[ObjectIdentifier(recipe)] { places.append((.recipe(recipe), text)) }
            }
            for tasting in tastings[ObjectIdentifier(cheese)] ?? [] {
                places.append((.tasting(tasting), FoldedText(folding: tasting.notes)))
            }
            for entry in entries[ObjectIdentifier(cheese)] ?? [] {
                places.append((.journalEntry(entry), FoldedText(folding: entry.text)))
            }
            return Page(cheese: cheese, places: places)
        }
    }

    /// The logs of one kind by the cheese each belongs to, newest first, read in one
    /// fetch. Asking each cheese for its logs would be a read apiece.
    private static func logs<Log: BookRecord>(
        _ model: Log.Type,
        in context: ModelContext,
        on cheese: KeyPath<Log, Cheese?>,
        dated date: KeyPath<Log, Date>
    ) throws -> [ObjectIdentifier: [Log]] {
        var ofCheeses: [ObjectIdentifier: [Log]] = [:]
        for log in LogOrder.newestFirst(try context.fetch(FetchDescriptor<Log>()), dated: date) {
            if let page = log[keyPath: cheese] {
                ofCheeses[ObjectIdentifier(page), default: []].append(log)
            }
        }
        return ofCheeses
    }

    /// The cheeses a query finds. A query is its words, with case and accents ignored;
    /// punctuation separates words, and an apostrophe is dropped. A cheese is found when
    /// each word appears somewhere in what search reads for it.
    ///
    /// A cheese is ranked first by the best place any of the words was found, in the
    /// design's order, so a cheese named by one of the words comes before a cheese that
    /// only mentions them; then by the last place it needed to find them all; then, among
    /// names, by how well the name fits the query; and then by page order.
    public func results(for query: String) -> [SearchResult] {
        let wholeQuery = FoldedText(folding: query)
        let words = wholeQuery.words
        // A query with no word in it finds nothing.
        guard !words.isEmpty else { return [] }
        var ranked: [(rank: Rank, result: SearchResult)] = []
        for (number, page) in pages.enumerated() {
            var found = Set<Int>()
            var everyWordFound = true
            for word in words {
                guard let place = page.places.firstIndex(where: { $0.text.holds(word) })
                else {
                    everyWordFound = false
                    break
                }
                found.insert(place)
            }
            // The places are held in the design's order, so their order is the row's.
            let matches = found.sorted().map { page.places[$0].match }
            guard everyWordFound, let best = matches.first, let worst = matches.last else {
                continue
            }
            let rank = Rank(
                bestTier: best.tier,
                worstTier: worst.tier,
                nameFit: page.places[0].text.fit(of: wholeQuery) ?? .none,
                page: number
            )
            ranked.append((rank, SearchResult(cheese: page.cheese, matches: matches)))
        }
        return ranked.sorted { $0.rank < $1.rank }.map(\.result)
    }
}

/// Text as search compares it, held as bytes, so that looking for a word in it is one
/// pass over memory. It is the folded text with each run of punctuation and symbols
/// made a space and every apostrophe dropped: "Saint-Nectaire" reads as two words,
/// "Salt+Pepper" as two, and "d'Ambert" as one, "dambert".
struct FoldedText {
    private let bytes: ContiguousArray<UInt8>

    init(folding text: String) {
        self.init(folded: NameFolding.fold(text))
    }

    /// For text that `NameFolding` has already folded.
    init(folded: some StringProtocol) {
        var bytes = ContiguousArray<UInt8>()
        bytes.reserveCapacity(folded.utf8.count)
        var owesSpace = false
        for scalar in folded.unicodeScalars {
            // Folding spells every apostrophe this way.
            if scalar == "'" { continue }
            if scalar == " " || Self.separatesWords(scalar) {
                owesSpace = !bytes.isEmpty
                continue
            }
            if owesSpace {
                bytes.append(Self.space)
                owesSpace = false
            }
            UTF8.encode(scalar) { bytes.append($0) }
        }
        self.bytes = bytes
    }

    private init(bytes: ContiguousArray<UInt8>) {
        self.bytes = bytes
    }

    /// The words of the text, which has one space between each two and none at either
    /// end. None is empty.
    var words: [FoldedText] {
        bytes.split(separator: Self.space).map { FoldedText(bytes: ContiguousArray($0)) }
    }

    private static let space = UInt8(ascii: " ")

    private static func separatesWords(_ scalar: Unicode.Scalar) -> Bool {
        scalar.isASCII ? asciiSeparators[Int(scalar.value)] : isPunctuationOrSymbol(scalar)
    }

    /// Asked once for each ASCII character, since most text is made of them.
    private static let asciiSeparators: [Bool] = (0..<128).map {
        isPunctuationOrSymbol(Unicode.Scalar(UInt8($0)))
    }

    /// Punctuation, and the symbols of arithmetic, money and the keyboard: `+ < = > | ~
    /// ^ $` and their kind. Nobody types them to find a cheese, so "salt+pepper" has to
    /// find "Salt + Pepper Jack". An emoji is left whole, as are the other pictures and
    /// signs, which a reader may well look for.
    private static func isPunctuationOrSymbol(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation,
            .initialPunctuation, .finalPunctuation, .otherPunctuation:
            true
        case .mathSymbol, .currencySymbol, .modifierSymbol:
            // A skin tone is a modifier symbol, and a few arrows are emoji.
            !scalar.properties.isEmoji
        default:
            false
        }
    }

    /// How well a text fits what was looked for in it, best first.
    enum Fit: Comparable {
        /// It is the whole text.
        case whole
        /// The text begins with it.
        case beginning
        /// A word of the text begins with it.
        case beginningOfAWord
        /// It is found inside a word.
        case inside
        /// For ranking a text in which it was not found.
        case none
    }

    /// The best fit of a word, or of several words in a row, in this text; nil when the
    /// text does not hold it. What is looked for is never empty.
    ///
    /// A place where a mark joins the last letter to make another letter is not a match:
    /// и is not found in й, nor か in が. A mark that makes no letter of its own, such as
    /// a Thai vowel sign, does not stop one, so a word is found while it is still being
    /// typed. UTF-8 cannot match from the middle of a character, so comparing bytes
    /// compares characters.
    func fit(of wanted: FoldedText) -> Fit? {
        guard let first = match(of: wanted, from: 0) else { return nil }
        if first == 0 {
            return wanted.bytes.count == bytes.count ? .whole : .beginning
        }
        var found = first
        // Nothing after the beginning fits better than the beginning of a word.
        while bytes[found - 1] != Self.space {
            guard let next = match(of: wanted, from: found + 1) else { return .inside }
            found = next
        }
        return .beginningOfAWord
    }

    /// Whether the text holds a word anywhere.
    func holds(_ wanted: FoldedText) -> Bool {
        match(of: wanted, from: 0) != nil
    }

    /// Where the text first holds what is wanted, at or after a byte, leaving out any
    /// place followed by a mark.
    private func match(of wanted: FoldedText, from start: Int) -> Int? {
        var start = start
        while let found = offset(of: wanted, from: start) {
            if !endsInsideALetter(at: found + wanted.bytes.count) { return found }
            start = found + 1
        }
        return nil
    }

    private func offset(of wanted: FoldedText, from start: Int) -> Int? {
        guard start < bytes.count else { return nil }
        return bytes.withUnsafeBytes { text in
            wanted.bytes.withUnsafeBytes { word in
                guard let base = text.baseAddress, let wordBase = word.baseAddress,
                    let found = memmem(base + start, text.count - start, wordBase, word.count)
                else { return nil }
                return base.distance(to: UnsafeRawPointer(found))
            }
        }
    }

    /// Whether a match that ends before this byte stops part way through a letter: the
    /// character that starts here is a combining mark, and Unicode composes it with the
    /// character before it into one. The text is decomposed, so й is read here as и and
    /// its mark. The byte is never the first: what was matched is never empty.
    private func endsInsideALetter(at offset: Int) -> Bool {
        // No ASCII character is a mark, and most matches are followed by one of those.
        guard offset < bytes.count, bytes[offset] >= 0x80 else { return false }
        var letterStart = offset - 1
        while letterStart > 0, bytes[letterStart] & 0xC0 == 0x80 { letterStart -= 1 }
        guard let mark = Self.firstScalar(of: bytes[offset...]),
            let letter = Self.firstScalar(of: bytes[letterStart..<offset])
        else { return false }
        switch mark.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: break
        default: return false
        }
        let pair = String(String.UnicodeScalarView([letter, mark]))
        return pair.precomposedStringWithCanonicalMapping.unicodeScalars.count == 1
    }

    private static func firstScalar(of bytes: ArraySlice<UInt8>) -> Unicode.Scalar? {
        var rest = bytes.makeIterator()
        var decoder = UTF8()
        guard case .scalarValue(let scalar) = decoder.decode(&rest) else { return nil }
        return scalar
    }
}
