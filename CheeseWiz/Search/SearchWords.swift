import CheeseWizCore
import Foundation

/// What a row of results says of the cheese it found.
struct SearchWords {
    let result: SearchResult
    let query: String
    let kinds: AttributeKinds

    /// A bit of the description: around the word where one was found there, or else its
    /// beginning.
    var description: String {
        let wasFoundThere = result.matches.contains(.description)
        return result.cheese.about.excerpt(around: wasFoundThere ? query : "", length: 120)
    }

    /// Where each word of the query was found.
    var matched: String { words(for: result.matches) }

    /// The same for an entry of Contents, which shows the name and the regions. Nil when every
    /// word was found in those.
    var matchedOutOfSight: String? {
        let outOfSight = result.matches.filter { match in
            switch match {
            case .name: false
            case .attribute(let value): kinds.kind(forKey: value.kindKey)?.geocodes != true
            case .description, .recipe, .tasting, .journalEntry: true
            }
        }
        return outOfSight.isEmpty ? nil : words(for: outOfSight)
    }

    private func words(for matches: [SearchMatch]) -> String {
        String(localized: .searchMatched(matches.map(words(for:)).inOneLine))
    }

    private func words(for match: SearchMatch) -> String {
        switch match {
        case .name: String(localized: .searchPlaceName)
        case .attribute(let value): kindName(of: value)
        case .description: String(localized: .searchPlaceDescription)
        case .recipe(let recipe): String(localized: .searchPlaceRecipe(recipe.displayName))
        case .tasting(let tasting): String(localized: .searchPlaceTasting(excerpt(tasting.notes)))
        case .journalEntry(let entry): String(localized: .searchPlaceJournal(excerpt(entry.text)))
        }
    }

    /// Search reads no value of a kind this version does not know.
    private func kindName(of value: AttributeValue) -> String {
        kinds.kind(forKey: value.kindKey)
            .map { String(localized: ContentsGrouping.kind($0).title).localizedLowercase } ?? ""
    }

    private func excerpt(_ note: String) -> String {
        note.excerpt(around: query, length: 60)
    }
}

extension String {
    /// About this many characters of the text in one line, with the first of the query's
    /// words that can be made out in it near the beginning. Search folds more than case and
    /// accents, and for a word it found by that, this is the beginning of the text.
    func excerpt(around query: String, length: Int) -> String {
        let space: Character = " "  // not displayed
        let text = split(whereSeparator: \.isWhitespace).joined(separator: String(space))
        guard text.count > length else { return text }
        let found = query.split(whereSeparator: \.isWhitespace).lazy.compactMap {
            text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive])?.lowerBound
        }.first
        var start = text.startIndex
        if let found, case let lead = text.distance(from: start, to: found), lead > length / 2 {
            // What follows the word matters more than what comes before it, unless the text
            // ends too soon to fill the line.
            let cut = text.index(start, offsetBy: min(lead - length / 4, text.count - length))
            start = text[cut..<found].firstIndex(of: space).map(text.index(after:)) ?? cut
        }
        var piece = text[start...].prefix(length)
        if piece.endIndex < text.endIndex, text[piece.endIndex] != space,
            let lastSpace = piece.lastIndex(of: space)
        {
            piece = piece[..<lastSpace]
        }
        let isCutBefore = start > text.startIndex
        let isCutAfter = piece.endIndex < text.endIndex
        return "\(isCutBefore ? "…" : "")\(piece)\(isCutAfter ? "…" : "")"  // not displayed
    }
}
