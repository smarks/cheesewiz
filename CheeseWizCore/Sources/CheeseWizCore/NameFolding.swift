import Foundation

/// Folds a name so that spellings a reader would call the same compare equal: "Comté",
/// "COMTE" and " comte " all fold to "comte". Page order, duplicate folding and search all
/// compare folded text.
///
/// Folded text is worked out when it is needed and never stored. Unicode promises that a
/// character's decomposition will not change, but not its lowercase form or its other
/// properties, and the lists below can change from one version of the app to the next.
/// Two devices may therefore fold a name differently; with nothing folded in the store,
/// neither can overwrite the other's answer through sync.
enum NameFolding {
    static func fold(_ text: String) -> String {
        // Text with no character beyond ASCII decomposes to itself, so that step is
        // skipped for it. Most of what a book holds is such text, and search folds all
        // of it.
        let decomposed =
            text.utf8.allSatisfy { $0 < 0x80 }
            ? text.lowercased()
            : decompose(text).lowercased()
        var folded = ""
        var owesSpace = false
        var followsLatinOrGreek = false
        for scalar in decomposed.unicodeScalars {
            if scalar.isASCII {
                // For an ASCII character the rules below come to these: a space is owed
                // or paid, and a backtick is an apostrophe. Asked first, they spare each
                // such character the lookups the others need.
                followsLatinOrGreek = ("a"..."z").contains(scalar)
                if asciiSpaces.contains(scalar.value) {
                    owesSpace = !folded.isEmpty
                    continue
                }
                if owesSpace {
                    folded.append(" ")
                    owesSpace = false
                }
                folded.unicodeScalars.append(scalar == "`" ? "'" : scalar)
                continue
            }
            if scalar.properties.isDefaultIgnorableCodePoint { continue }
            if isAccent(scalar) {
                if followsLatinOrGreek { continue }
            } else {
                followsLatinOrGreek = isLatinOrGreek(scalar)
            }
            if scalar.properties.isWhitespace {
                // A run of spaces becomes one, and only between words.
                owesSpace = !folded.isEmpty
                continue
            }
            if owesSpace {
                folded.append(" ")
                owesSpace = false
            }
            if let plain = plainSpellings[scalar] {
                folded.append(plain)
            } else if scalar.properties.generalCategory == .dashPunctuation {
                folded.append("-")
            } else {
                folded.unicodeScalars.append(scalar)
            }
        }
        return folded
    }

    /// Splits each accented letter into the letter and its mark, and spells out ligatures
    /// and wide and narrow forms.
    private static func decompose(_ text: String) -> String {
        // Done first, because decomposing spells a spacing acute as a space and a mark.
        let scalars = text.unicodeScalars.map { spacingAcutes.contains($0) ? "'" : $0 }
        return String(String.UnicodeScalarView(scalars)).decomposedStringWithCompatibilityMapping
    }

    /// The ASCII characters Unicode counts as white space: tab to carriage return, and
    /// the space.
    private static let asciiSpaces: Set<UInt32> = [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20]

    /// The acute accent that stands alone, which is typed for an apostrophe, in its two
    /// encodings.
    private static let spacingAcutes: Set<Unicode.Scalar> = ["\u{00B4}", "\u{1FFD}"]

    /// The blocks of combining marks that are accents on Latin and Greek letters.
    private static let accentBlocks: [ClosedRange<UInt32>] = [
        0x0300...0x036F,
        0x1AB0...0x1AFF,
        0x1DC0...0x1DFF,
        0x20D0...0x20FF,
        0xFE20...0xFE2F,
    ]

    private static func isAccent(_ scalar: Unicode.Scalar) -> Bool {
        accentBlocks.contains { $0.contains(scalar.value) }
    }

    /// The letters an accent is dropped from. Elsewhere a mark makes a different letter or
    /// a different word: Cyrillic й is not и, and in Thai and Devanagari marks are vowels.
    private static let latinAndGreekBlocks: [ClosedRange<UInt32>] = [
        0x0041...0x005A,
        0x0061...0x007A,
        0x00C0...0x02AF,
        0x1E00...0x1EFF,
        0x2C60...0x2C7F,
        0xA720...0xA7FF,
        0xAB30...0xAB6F,
        0x0370...0x03FF,
        0x1F00...0x1FFF,
    ]

    private static func isLatinOrGreek(_ scalar: Unicode.Scalar) -> Bool {
        latinAndGreekBlocks.contains { $0.contains(scalar.value) }
    }

    /// Lowercase letters and marks that do not decompose, with the plain spelling to
    /// compare them by.
    private static let plainSpellings: [Unicode.Scalar: String] = [
        "ß": "ss",  // Weißlacker
        "æ": "ae",  // Præstost
        "œ": "oe",  // Cœur de Neufchâtel
        "ø": "o",  // Samsø
        "ð": "d",  // Höfðingi
        "þ": "th",
        "đ": "d",
        "ł": "l",  // Gołka
        "ı": "i",  // Sıkma
        "ħ": "h",
        "ς": "σ",  // a sigma at the end of a Greek word
        // What is typed, or put in by a keyboard, for an apostrophe.
        "\u{2018}": "'",
        "\u{2019}": "'",  // Fourme d’Ambert
        "\u{02BC}": "'",
        "\u{02BB}": "'",  // the ʻokina
        "\u{2032}": "'",
        "`": "'",
    ]
}
