import CheeseWizCore
import Foundation
import Testing

@testable import CheeseWiz

/// What the screens of Settings do to the book and to the theme, without the screens.
/// `MacSettingsTests` has their windows, and `SettingsScreenTests` works them on a device.
@MainActor
struct SettingsTests {
    // MARK: The theme

    @Test func aChosenThemeIsThereAfterARelaunch() throws {
        let defaults = try TestOpenBook.emptyDefaults()
        let setting = ThemeSetting(defaults: defaults)
        #expect(setting.theme.id == "notebook")
        for theme in Theme.all.reversed() {
            setting.choose(theme)
            #expect(setting.theme.id == theme.id)
            #expect(ThemeSetting(defaults: defaults).theme.id == theme.id)
        }
    }

    @Test func anUnknownStoredThemeFallsBackToTheDefaultAndIsLeftStored() throws {
        let defaults = try TestOpenBook.emptyDefaults()
        defaults.set("plain", forKey: "theme")
        #expect(ThemeSetting(defaults: defaults).theme.id == "plain")
        // A later version may have it, on the day the reader goes back to that.
        defaults.set("slate", forKey: "theme")
        #expect(ThemeSetting(defaults: defaults).theme.id == "notebook")
        #expect(defaults.string(forKey: "theme") == "slate")
    }

    // MARK: Lists

    /// Feta and Manchego from sheep, Brie from the cow; "Ewe" is another word for the first.
    private struct Milks {
        let test: TestOpenBook
        let kind: AttributeKind

        @MainActor
        init() throws {
            test = try TestOpenBook(cheeses: "Brie", "Feta", "Manchego")
            kind = try #require(test.book.kinds.kind(forKey: "milk"))
            try tick("Cow", on: "Brie")
            try tick("Sheep", on: "Feta")
            try tick("Ewe", on: "Feta")
            try tick("Ewe", on: "Manchego")
        }

        @MainActor
        func tick(_ name: String, on cheese: String) throws {
            let cheese = try #require(test.book.snapshot.cheeses.first { $0.name == cheese })
            test.book.change { try $0.tick($0.value(ofKind: kind, named: name), on: cheese) }
        }

        @MainActor
        func editor(of name: String) throws -> ValueEditor {
            let value = try #require(test.book.snapshot.value(ofKind: kind, named: name))
            return ValueEditor(book: test.book, kind: kind, value: value)
        }

        /// What the open page of this cheese shows.
        @MainActor
        func shown(on cheese: String) throws -> [String] {
            let cheese = try #require(test.book.snapshot.cheeses.first { $0.name == cheese })
            test.book.turn(to: cheese)
            return CheeseValues(of: cheese, in: test.book).rows
                .first { $0.kind == kind }?.names ?? []
        }

        @MainActor var names: [String] {
            test.book.snapshot.values(ofKind: kind).map(\.name)
        }
    }

    @Test func aNewNameIsOnThePagesThatShowTheValue() throws {
        let milks = try Milks()
        let editor = try milks.editor(of: "Ewe")
        editor.typedName = "  Dairy   ewe\n"
        #expect(editor.nameProblem == nil)
        #expect(editor.commitName())
        #expect(editor.question == nil)
        #expect(editor.typedName == editor.value.name)
        #expect(milks.names == ["Cow", editor.value.name, "Sheep"])
        #expect(try milks.shown(on: "Manchego") == [editor.value.name])
        let reopened = try milks.test.reopened()
        // A value can be read only as long as its book is there.
        withExtendedLifetime(reopened) {
            let names = reopened.snapshot.values(ofKind: milks.kind).map(\.name)
            #expect(names == milks.names)
        }
    }

    /// In the middle of a name, which may yet become another.
    @Test func aNameTheValueCannotHaveStaysInTheFieldWhenTheAppIsLeft() throws {
        let milks = try Milks()
        let editor = try milks.editor(of: "Ewe")
        for typed in ["Sheep", " "] {
            editor.typedName = typed
            editor.saveTypedName()
            #expect(editor.typedName == typed)
            #expect(editor.question == nil)
            #expect(milks.names == ["Cow", "Ewe", "Sheep"])
        }
        #expect(milks.test.book.troubles.isEmpty)
    }

    /// Another spelling of the value's own name is no other value's.
    @Test func theSpellingOfANameCanBeChanged() throws {
        let milks = try Milks()
        let editor = try milks.editor(of: "Cow")
        editor.typedName = "COW"
        #expect(editor.nameProblem == nil)
        #expect(editor.commitName())
        #expect(milks.names == ["COW", "Ewe", "Sheep"])
    }

    @Test func aNameThatShowsNothingIsDropped() throws {
        let milks = try Milks()
        let editor = try milks.editor(of: "Cow")
        editor.typedName = "  "
        #expect(editor.nameProblem.map { String(localized: $0) } == String(localized: .reasonEmptyName))
        #expect(editor.commitName())
        #expect(editor.typedName == "Cow")
        #expect(milks.names == ["Cow", "Ewe", "Sheep"])
        #expect(milks.test.book.troubles.isEmpty)
    }

    /// The question counts the page that shows both once, and nothing is done before the
    /// answer.
    @Test func aNameThatAnotherValueHasIsAskedAboutAndThenMerged() throws {
        let milks = try Milks()
        let editor = try milks.editor(of: "Ewe")
        editor.typedName = "sheep"
        #expect(
            editor.nameProblem.map { String(localized: $0) }
                == "“Sheep” is in the list already. You will be asked whether to merge the two."
        )
        #expect(!editor.commitName())
        #expect(milks.names == ["Cow", "Ewe", "Sheep"])
        let question = try #require(editor.question)
        #expect(String(localized: question.title) == "Merge “Ewe” into “Sheep”?")
        #expect(
            String(localized: question.message)
                == "2 cheeses will show “Sheep”. “Ewe” leaves the list. This cannot be undone."
        )

        question.yes()
        #expect(milks.names == ["Cow", "Sheep"])
        #expect(editor.value.name == "Sheep")
        #expect(editor.typedName == "Sheep")
        #expect(editor.pageCount == 2)
        #expect(try milks.shown(on: "Feta") == ["Sheep"])
        #expect(try milks.shown(on: "Manchego") == ["Sheep"])
        #expect(try milks.shown(on: "Brie") == ["Cow"])
    }

    @Test func decliningTheMergeCancelsTheRename() throws {
        let milks = try Milks()
        let editor = try milks.editor(of: "Ewe")
        editor.typedName = "Sheep"
        editor.commitName()
        try #require(editor.question).no()
        #expect(editor.typedName == "Ewe")
        #expect(milks.names == ["Cow", "Ewe", "Sheep"])
        #expect(try milks.shown(on: "Feta") == ["Ewe", "Sheep"])
    }

    @Test func aValueIsMergedIntoOneChosenFromTheOthers() throws {
        let milks = try Milks()
        try milks.tick("Goat", on: "Brie")
        let editor = try milks.editor(of: "Goat")
        #expect(editor.others().map(\.name) == ["Cow", "Ewe", "Sheep"])
        #expect(editor.others(matching: "e").map(\.name) == ["Ewe", "Sheep"])
        #expect(editor.others(matching: "goat").isEmpty)

        let cow = try #require(editor.others().first)
        editor.questionOfMerging(into: cow).yes()
        #expect(try milks.shown(on: "Brie") == ["Cow"])
        #expect(milks.names == ["Cow", "Ewe", "Sheep"])
    }

    @Test func aDeletedValueLeavesTheListAndThePagesItsQuestionCounted() throws {
        let milks = try Milks()
        let editor = try milks.editor(of: "Ewe")
        editor.askToDelete()
        let question = try #require(editor.question)
        #expect(String(localized: question.title) == "Delete “Ewe”?")
        #expect(
            String(localized: question.message)
                == "2 cheeses use it, and will no longer show it. This cannot be undone."
        )
        #expect(!editor.isDeleted)

        question.yes()
        #expect(editor.isDeleted)
        #expect(milks.names == ["Cow", "Sheep"])
        #expect(try milks.shown(on: "Feta") == ["Sheep"])
        #expect(try milks.shown(on: "Manchego").isEmpty)
        // The page of the value is closed after this, and leaving it changes nothing.
        editor.typedName = "Sheep"
        #expect(editor.commitName())
        #expect(milks.test.book.troubles.isEmpty)
    }

    /// The name typed just before counts as typed, though no field was left.
    @Test func deletingAsksAboutTheNameJustTyped() throws {
        let milks = try Milks()
        let editor = try milks.editor(of: "Cow")
        editor.typedName = "Jersey cow"
        editor.askToDelete()
        #expect(try String(localized: #require(editor.question).title) == "Delete “Jersey cow”?")

        editor.question = nil
        editor.typedName = "Sheep"
        editor.askToDelete()
        #expect(
            try String(localized: #require(editor.question).title)
                == "Merge “Jersey cow” into “Sheep”?"
        )
    }

    @Test func aValueNoCheeseUsesIsSaidToBeUnused() throws {
        let milks = try Milks()
        milks.test.book.change { _ = try $0.value(ofKind: milks.kind, named: "Yak") }
        milks.test.book.change { _ = try $0.value(ofKind: milks.kind, named: "Reindeer") }
        let editor = try milks.editor(of: "Yak")
        let reindeer = try #require(editor.others().first { $0.name == "Reindeer" })
        #expect(
            String(localized: editor.questionOfMerging(into: reindeer).message)
                == "No cheese uses either, not counting those in Deleted. "
                + "“Yak” leaves the list. This cannot be undone."
        )
        editor.askToDelete()
        #expect(
            try String(localized: #require(editor.question).message)
                == "No cheese uses it, not counting those in Deleted. "
                + "One that comes back from there comes back without it."
        )
    }

    // MARK: Starter cheeses

    @Test func restoringBringsBackWhatIsMissingAndNothingElse() throws {
        let test = try TestOpenBook(cheeses: "Zamorano", starterFile: .init())
        let starters = try StarterCheeses(book: test.book)
        #expect(starters.missing.isEmpty)
        let all = test.book.snapshot.cheeses.map(\.name)
        #expect(all.count == 41)

        for name in ["Feta", "Zamorano", "Brie de Meaux", "Gouda"] {
            let cheese = test.book.snapshot.cheeses.first { $0.name == name }
            try test.book.delete(#require(cheese, "\(name)"))
        }
        // The reader's own is none of the starter cheeses.
        #expect(starters.missing.map(\.name) == ["Brie de Meaux", "Feta", "Gouda"])

        try starters.restore(#require(starters.missing.first { $0.name == "Feta" }))
        #expect(starters.missing.map(\.name) == ["Brie de Meaux", "Gouda"])
        #expect(test.book.snapshot.cheeses.count == 38)

        starters.restoreAll()
        #expect(starters.missing.isEmpty)
        #expect(test.book.snapshot.cheeses.map(\.name) == all.filter { $0 != "Zamorano" })
        #expect(test.book.snapshot.deletedCheeses.map(\.name) == ["Zamorano"])
    }

    // MARK: What the app says of itself

    /// A photo's own credit is held to its list by `PhotoCreditTests` in the core.
    @Test func theAppCarriesTheCreditAndThePictureOfEveryStarterPhoto() throws {
        let credits = try PhotoCredit.bundled()
        #expect(credits.count >= 38)
        for credit in credits {
            #expect(!credit.author.isEmpty && !credit.license.isEmpty, "\(credit.id)")
            #expect(credit.licenseLink.scheme == "https", "\(credit.id)")
            #expect(credit.source.scheme == "https", "\(credit.id)")
            #expect(try credit.picture(longestSide: 100).width > 0, "\(credit.id)")
        }
    }

    @Test func thePrivacyPolicyIsInTheApp() throws {
        let policy = try PrivacyPolicy.bundled()
        let headings = policy.paragraphs.filter(\.isHeading).map { String($0.text.characters) }
        #expect(headings.contains("Maps") && headings.contains("Your book"))
        let words = policy.paragraphs.map { String($0.text.characters) }
        #expect(words.contains { $0.hasPrefix("CheeseWiz collects no data.") })
        // No mark of Markdown is left to be read.
        #expect(!words.contains { $0.contains(/[#*\[\]]/) })
        let links = policy.paragraphs.flatMap { $0.text.runs.compactMap(\.link) }
        #expect(links == [WebAddress.source.appending(path: "issues")])
    }

    /// PRIVACY.md says that it does not. The system asks for one of these sentences before
    /// it lets an app do so, and whoever adds one has the policy to change.
    @Test func theAppCannotAskWhereTheReaderIs() {
        let keys = Bundle.main.infoDictionary?.keys.map { $0 } ?? []
        #expect(!keys.isEmpty)
        #expect(keys.filter { $0.hasPrefix("NSLocation") }.isEmpty)
    }
}
