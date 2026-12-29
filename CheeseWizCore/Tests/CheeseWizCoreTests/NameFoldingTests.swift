import Foundation
import Testing

@testable import CheeseWizCore

struct NameFoldingTests {
    @Test(arguments: [
        ("Comté", "comte"),
        ("COMTÉ", "comte"),
        // The accent as a separate mark, as some keyboards and files give it.
        ("Comte\u{0301}", "comte"),
        ("Époisses", "epoisses"),
        ("Brillat-Savarin", "brillat-savarin"),
        ("Tomme de Savoie", "tomme de savoie"),
        // Two marks on one letter.
        ("Phở", "pho"),
    ])
    func caseAndAccentsAreIgnored(name: String, folded: String) {
        #expect(NameFolding.fold(name) == folded)
    }

    @Test(arguments: [
        "  Tomme de Savoie  ",
        "Tomme   de \t Savoie",
        "Tomme de\nSavoie",
        // A no-break space and a narrow no-break space, which French typing produces.
        "Tomme\u{00A0}de\u{202F}Savoie",
        // An ideographic space.
        "Tomme\u{3000}de Savoie",
    ])
    func spacesAroundAndRepeatedSpacesAreIgnored(name: String) {
        #expect(NameFolding.fold(name) == "tomme de savoie")
    }

    @Test(arguments: [
        ("Cœur de Neufchâtel", "coeur de neufchatel"),
        ("Præstost", "praestost"),
        ("Weißlacker", "weisslacker"),
        ("WEISSLACKER", "weisslacker"),
        ("WEIẞLACKER", "weisslacker"),
        ("Samsø", "samso"),
        ("Höfðingi", "hofdingi"),
        ("Gołka", "golka"),
        ("Sıkma", "sikma"),
        ("KAŞAR PEYNİRİ", "kasar peyniri"),
        ("Ġbejna", "gbejna"),
        ("Ĳsselkaas", "ijsselkaas"),
        // The single-character ligature a word processor makes of "ffi".
        ("A\u{FB03}né", "affine"),
        // Full-width letters, as typed on a Japanese keyboard.
        ("Ｂｒｉｅ", "brie"),
    ])
    func ligaturesAndLettersThatDoNotDecomposeGetAPlainSpelling(name: String, folded: String) {
        #expect(NameFolding.fold(name) == folded)
    }

    @Test(arguments: [
        ("Fourme d\u{2019}Ambert", "fourme d'ambert"),
        ("Fourme d'Ambert", "fourme d'ambert"),
        // An acute accent, a backtick and an ʻokina, each typed for the apostrophe.
        ("Fourme d\u{00B4}Ambert", "fourme d'ambert"),
        ("Fourme d`Ambert", "fourme d'ambert"),
        ("Fourme d\u{02BB}Ambert", "fourme d'ambert"),
        // A no-break hyphen and an en dash.
        ("Saint\u{2011}Nectaire", "saint-nectaire"),
        ("Saint\u{2013}Nectaire", "saint-nectaire"),
        // A soft hyphen and a zero-width space are not seen, so they are not compared.
        ("Em\u{00AD}men\u{200B}tal", "emmental"),
    ])
    func apostrophesAndDashesFoldToThePlainOnes(name: String, folded: String) {
        #expect(NameFolding.fold(name) == folded)
    }

    @Test func greekFoldsCaseAndAccentsToo() {
        #expect(NameFolding.fold("Ανθότυρος") == NameFolding.fold("ΑΝΘΟΤΥΡΟΣ"))
        #expect(NameFolding.fold("Φέτα") == "φετα")
    }

    @Test func cyrillicFoldsCase() {
        #expect(NameFolding.fold("БРЫНЗА") == "брынза")
        #expect(NameFolding.fold("СЫРОЙ") == "сырой")
    }

    /// Outside Latin and Greek a combining mark makes another letter, or is a vowel, so
    /// two words that differ by one are different words.
    @Test(arguments: [
        ("мой", "мои"),
        ("ёлка", "елка"),
        ("ชีส", "ชส"),
        ("पनीर", "पनर"),
        ("チーズ", "チース"),
    ])
    func marksThatAreLettersAreKept(word: String, withoutItsMark: String) {
        #expect(NameFolding.fold(word) != NameFolding.fold(withoutItsMark))
        #expect(NameFolding.fold(word) == word)
    }

    @Test func nothingButSpacesFoldsToNothing() {
        #expect(NameFolding.fold("") == "")
        #expect(NameFolding.fold(" \t\u{00A0}") == "")
    }

    /// Folding what is already folded changes nothing. Nothing depends on it, since no
    /// folded text is kept; it is here as a check on the lists, where a plain spelling
    /// that itself needed folding would show. Checked for every character there is.
    @Test func foldingTwiceIsFoldingOnceForEveryCharacter() {
        var changed: [String] = []
        for value in UInt32(0)...0x10FFFF {
            guard let scalar = Unicode.Scalar(value) else { continue }
            // Between letters, so that a space is not trimmed away as an edge.
            let once = NameFolding.fold("a\(scalar)b")
            let twice = NameFolding.fold(once)
            if !once.unicodeScalars.elementsEqual(twice.unicodeScalars) {
                changed.append(String(value, radix: 16))
            }
        }
        #expect(changed == [])
    }

    /// ASCII text takes a shorter way through folding, so each of its characters is held
    /// to the rules here: letters in lowercase, the six spaces as a space, a backtick as
    /// an apostrophe, and the rest as it is.
    @Test func everyASCIICharacterFoldsByTheSameFewRules() {
        let spaces: Set<UInt8> = [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20]
        for code in UInt8(0)..<128 {
            let character = String(UnicodeScalar(code))
            let lowercase = code >= 0x41 && code <= 0x5A ? String(UnicodeScalar(code + 0x20)) : character
            let isLetter = (0x61...0x7A).contains(lowercase.utf8.first ?? 0)
            let between: String
            let alone: String
            if spaces.contains(code) {
                (between, alone) = ("a b", "")
            } else if character == "`" {
                (between, alone) = ("a'b", "'")
            } else {
                (between, alone) = ("a" + lowercase + "b", lowercase)
            }
            #expect(NameFolding.fold("a" + character + "b") == between, "U+\(code) between letters")
            #expect(NameFolding.fold(character) == alone, "U+\(code) alone")
            // The same in text that is not all ASCII, which takes the longer way.
            #expect(NameFolding.fold("é" + character + "b") == "e" + between.dropFirst(), "U+\(code) after é")
            // An accent is dropped after a letter and kept after anything else.
            let accented = NameFolding.fold("x" + character + "\u{0301}")
            let kept = spaces.contains(code) ? "x \u{0301}" : "x" + alone + "\u{0301}"
            #expect(accented == (isLetter ? "x" + lowercase : kept), "U+\(code) before an accent")
        }
    }
}
