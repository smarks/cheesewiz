import Foundation
import Testing

@testable import CheeseWizCore

struct NameOrderTests {
    @Test func pagesAreOrderedByFoldedName() throws {
        let testBook = try TestBook()
        let typed = ["Zamorano", "époisses", "Brie de Meaux", "Ädelost", "brie", "Comté", "Cœur de Neufchâtel"]
        for name in typed { testBook.book.addCheese(named: name) }
        #expect(try testBook.book.snapshot().cheeses.map(\.name) == [
            "Ädelost", "brie", "Brie de Meaux", "Cœur de Neufchâtel", "Comté", "époisses", "Zamorano",
        ])
    }

    /// Contents lists them last, and a new cheese is the last page until it has a name.
    @Test func namesThatBeginWithNoLetterComeLastAsInContents() throws {
        let testBook = try TestBook()
        for name in ["", "Zamorano", "1924 Bleu", "Brie", "   "] {
            testBook.book.addCheese(named: name)
        }
        let snapshot = try testBook.book.snapshot()
        let names = snapshot.cheeses.map(\.name)
        #expect(names.prefix(2) == ["Brie", "Zamorano"])
        #expect(Set(names.suffix(3)) == ["", "   ", "1924 Bleu"])
        let listed = try snapshot.contents(groupedBy: .alphabetical).flatMap(\.rows)
        #expect(listed.map(\.cheese.recordIdentifier) == snapshot.cheeses.map(\.recordIdentifier))
    }

    @Test func recordsOfOneNameAreOrderedByIdentifier() throws {
        let identifiers = [
            "FFFFFFFF-0000-4000-8000-000000000000", "0A000000-0000-4000-8000-000000000000",
            "00000000-0000-4000-8000-0000000000FF", "00000000-0000-4000-8000-000000000100",
        ].compactMap(UUID.init(uuidString:))
        let cheeses = identifiers.map { Cheese(name: "Comté", recordIdentifier: $0) }
        #expect(NameOrder.sorted(cheeses, by: \.name).map(\.recordIdentifier.uuidString) == [
            "00000000-0000-4000-8000-0000000000FF", "00000000-0000-4000-8000-000000000100",
            "0A000000-0000-4000-8000-000000000000", "FFFFFFFF-0000-4000-8000-000000000000",
        ])
    }

    /// Keepers and page order both rest on comparing identifiers, so the comparison is
    /// pinned: byte by byte from the first, which is the order of their text.
    @Test func identifiersCompareAsTheirTextDoes() throws {
        let texts = [
            "00000000-0000-0000-0000-000000000001", "00000000-0000-0000-0000-000000000100",
            "00000000-0000-0000-0001-000000000000", "0000000A-0000-0000-0000-000000000000",
            "00000010-0000-0000-0000-000000000000", "7FFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF",
            "80000000-0000-0000-0000-000000000000", "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF",
        ]
        let identifiers = try texts.map { try #require(UUID(uuidString: $0)) }
        #expect(identifiers.shuffled().sorted().map(\.uuidString) == texts)
    }

    // MARK: Under another locale

    private static let typed = [
        "Zamorano", "époisses", "Idiazabal", "Brie de Meaux", "Ädelost", "İzmir Tulum", "brie", "Comté",
        "ibores", "Cœur de Neufchâtel",
    ]
    private static let ordered = [
        "Ädelost", "brie", "Brie de Meaux", "Cœur de Neufchâtel", "Comté", "époisses", "ibores",
        "Idiazabal", "İzmir Tulum", "Zamorano",
    ]
    private static let orderMark = "name-order: "

    private static func order(of names: [String]) -> [String] {
        NameOrder.sorted(names.map { Cheese(name: $0) }, by: \.name).map(\.name)
    }

    @Test func theOrderDoesNotRestOnALocale() {
        #expect(Self.order(of: Self.typed) == Self.ordered)
    }

    /// For an exit test's child: puts the process under a locale, shows that the locale is
    /// in force by a comparison it changes, then prints the order of the names.
    private static func printOrder(
        under locale: String,
        language: String,
        inForceWhen localeChangesAnAnswer: () -> Bool
    ) -> Never {
        ExitTestChild.endIfStillRunningAfterHalfAMinute()
        // Before anything asks for the locale: a process reads it once and keeps it.
        UserDefaults.standard.setVolatileDomain(
            ["AppleLocale": locale, "AppleLanguages": [language]],
            forName: UserDefaults.argumentDomain
        )
        guard Locale.current.identifier == locale else {
            ExitTestChild.fail("the locale is \(Locale.current.identifier), not \(locale)")
        }
        guard localeChangesAnAnswer() else {
            ExitTestChild.fail("\(locale) is set, and comparisons do not follow it")
        }
        print(orderMark + order(of: typed).joined(separator: "|"))
        exit(EXIT_SUCCESS)
    }

    private static func expectOrder(printedBy result: ExitTest.Result?) {
        let printed = ExitTestChild.output(of: result).split(whereSeparator: \.isNewline)
            .map(String.init).filter { $0.hasPrefix(orderMark) }
        let expected: String = orderMark + ordered.joined(separator: "|")
        #expect(printed == [expected])
    }

    /// Swedish sorts Ä after Z, and the book does not: page 9 has to be the same page on
    /// a phone set to Swedish and a Mac set to English.
    @Test(.timeLimit(.minutes(1)))
    func theOrderIsTheSameOnADeviceSetToSwedish() async {
        let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
            NameOrderTests.printOrder(under: "sv_SE", language: "sv-SE") {
                ["Zamorano", "Ädelost"].sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                    == ["Zamorano", "Ädelost"]
            }
        }
        Self.expectOrder(printedBy: result)
    }

    /// Turkish lowercases I to a dotless ı, which would move Idiazabal past Zamorano.
    @Test(.timeLimit(.minutes(1)))
    func theOrderIsTheSameOnADeviceSetToTurkish() async {
        let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
            NameOrderTests.printOrder(under: "tr_TR", language: "tr-TR") {
                "I".lowercased(with: .current) == "ı"
            }
        }
        Self.expectOrder(printedBy: result)
    }
}
