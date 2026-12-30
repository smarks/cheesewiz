import Foundation

/// A name typed for a value or a tag, made ready to keep and to compare.
public struct TypedName {
    /// What is kept: the name as typed, on one line, without the spaces around it.
    public let text: String
    /// What two names are compared by.
    public let folded: String

    init(_ typed: String) throws {
        guard let name = TypedName(showing: typed) else { throw BookError.emptyName }
        self = name
    }

    /// Nil for a name that shows nothing, which could be neither read nor picked. For a
    /// reading, where such a name is simply the name of no value.
    public init?(showing typed: String) {
        // By character, so that a return and a line feed typed as one break give one space.
        let onOneLine = typed.map { $0.unicodeScalars.allSatisfy(Self.breaksLine) ? " " : $0 }
        text = String(onOneLine).trimmingCharacters(in: .whitespacesAndNewlines)
        folded = NameFolding.fold(text)
        guard folded.unicodeScalars.contains(where: Self.shows) else { return nil }
    }

    /// Line breaks, tabs and the other control characters, which a name on one line
    /// cannot hold.
    private static func breaksLine(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .lineSeparator, .paragraphSeparator: true
        default: false
        }
    }

    /// Whether a character puts anything on the page: a letter, a digit, a punctuation
    /// mark or a symbol. An accent with no letter under it does not count, nor does a
    /// character with no meaning assigned. It is asked of the folded name, from which
    /// folding has already dropped the letters that are never drawn.
    private static func shows(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
            .decimalNumber, .letterNumber, .otherNumber,
            .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation,
            .initialPunctuation, .finalPunctuation, .otherPunctuation,
            .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol:
            !blankSymbols.contains(scalar)
        default:
            false
        }
    }

    /// Symbols that are blank, or that stand for something missing: the empty braille
    /// cell, and the two replacement characters.
    private static let blankSymbols: Set<Unicode.Scalar> = ["\u{2800}", "\u{FFFC}", "\u{FFFD}"]
}
