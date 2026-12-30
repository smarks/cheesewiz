import CheeseWizCore
import Testing

@testable import CheeseWiz

@MainActor
struct TypedTagTests {
    private let test: TestOpenBook
    private let brie: Cheese
    private let comte: Cheese
    private let kind: AttributeKind
    private var book: OpenBook { test.book }

    init() throws {
        test = try TestOpenBook(cheeses: "Brie", "Comté")
        brie = try #require(test.book.snapshot.cheeses.first)
        comte = try #require(test.book.snapshot.cheeses.last)
        kind = try #require(test.book.kinds.kind(forKey: "tag"))
    }

    /// Does what the field does when its text has changed.
    private func type(_ text: String, on cheese: Cheese? = nil) {
        book.typeTag(text, ofKind: kind, on: cheese ?? brie)
        book.addTagsEnded()
    }

    private func tags(of cheese: Cheese, in book: OpenBook? = nil) -> [String] {
        (book ?? self.book).snapshot.values(tickedOn: cheese).map(\.name)
    }

    // MARK: Adding

    @Test func aTypedTagIsAddedAndKept() throws {
        type("holiday board")
        #expect(tags(of: brie).isEmpty)
        #expect(book.typedTag?.text == "holiday board")
        book.addTypedTag()
        #expect(tags(of: brie) == ["holiday board"])
        #expect(book.typedTag == nil)
        let reopened = try test.reopened()
        let kept = try #require(reopened.snapshot.cheeses.first)
        #expect(tags(of: kept, in: reopened) == ["holiday board"])
    }

    @Test func aTagTypedInOtherLettersIsTheSameTag() {
        type("Café,", on: comte)
        type("CAFE,")
        #expect(tags(of: brie) == ["Café"])
        #expect(book.snapshot.values(ofKind: kind).count == 1)
    }

    @Test func aCommaInAPastedTextMakesSeveralTags() {
        type("summer, gift idea,, Summer , from the mar")
        #expect(tags(of: brie) == ["gift idea", "summer"])
        #expect(book.typedTag?.text == " from the mar")
        type("from the market,")
        #expect(tags(of: brie) == ["from the market", "gift idea", "summer"])
        #expect(book.typedTag == nil)
    }

    /// A field that is given its text without it loses letters typed at that moment.
    @Test func theSpaceAfterACommaStaysInTheFieldAndIsNoPartOfATag() throws {
        type("gift idea,", on: comte)
        type("holiday,")
        type(" ")
        // Nothing is said of it, as of an empty field.
        #expect(book.typedTag?.text == " ")
        #expect(book.tagOffer == nil)
        #expect(!book.moveAmongSuggestedTags(1))

        let offer = try offer(for: " gi")
        #expect(book.typedTag?.text == " gi")
        #expect(offer.suggestions.map(\.name) == ["gift idea"])
        #expect(offer.whole == .new("gi"))
        #expect(try self.offer(for: " gift idea").whole == .suggested)

        type(" gift,")
        #expect(tags(of: brie) == ["gift", "holiday"])
        type(" ")
        book.saveEdits()
        #expect(book.typedTag == nil)
        #expect(tags(of: brie) == ["gift", "holiday"])
        #expect(book.troubles.isEmpty)
    }

    @Test func aJapaneseOrChineseCommaEndsATagToo() {
        type("冬、贈り物，gift")
        #expect(Set(tags(of: brie)) == ["冬", "贈り物"])
        #expect(book.typedTag?.text == "gift")
    }

    @Test func eachLineOfAPastedTextIsATagAndTheLastGoesOnBeingTyped() {
        type("summer\ngift idea\r\n\nfrom the, mar")
        #expect(tags(of: brie) == ["from the", "gift idea", "summer"])
        #expect(book.typedTag?.text == " mar")
        type("winter\n")
        #expect(tags(of: brie) == ["from the", "gift idea", "summer", "winter"])
        #expect(book.typedTag == nil)
    }

    @Test func aSuggestedTagIsAddedInPlaceOfTheText() throws {
        type("gift idea,", on: comte)
        type("gi")
        let tag = try #require(book.snapshot.values(ofKind: kind).first)
        book.addSuggestedTag(tag, to: brie)
        #expect(tags(of: brie) == ["gift idea"])
        #expect(book.typedTag == nil)
        #expect(book.snapshot.values(ofKind: kind).count == 1)
    }

    // MARK: Leaving

    @Test func textLeftInTheFieldBecomesATagOfTheCheeseItWasTypedOn() throws {
        type("gift")
        book.turnPage(.next)
        #expect(tags(of: brie) == ["gift"])
        #expect(tags(of: comte).isEmpty)

        type("late", on: comte)
        book.saveEdits()
        #expect(tags(of: comte) == ["late"])
        // Held, because its records cannot be read once it is gone.
        let reopened = try test.reopened()
        #expect(reopened.snapshot.values(ofKind: kind).map(\.name) == ["gift", "late"])
    }

    @Test func aNewCheeseMakesATagOfTheTextOnThePageLeft() {
        type("gift")
        book.addCheese()
        #expect(book.typedTag == nil)
        #expect(tags(of: brie) == ["gift"])
    }

    @Test func textStaysInTheFieldWhileTheTypingOnlyPauses() {
        type("gi")
        book.rename(brie, to: "Brie de Meaux")
        book.saveRecords()
        #expect(!book.hasUnsavedEdits)
        #expect(book.typedTag?.text == "gi")
        #expect(tags(of: brie).isEmpty)
    }

    @Test func textThatShowsNothingIsLeftWithoutATag() {
        type("\u{200B}")
        book.saveEdits()
        #expect(book.typedTag == nil)
        #expect(book.snapshot.values(ofKind: kind).isEmpty)
        #expect(book.troubles.isEmpty)
    }

    // MARK: Taking off

    @Test func aTagIsTakenOffThisCheeseOnlyAndTheTypingGoesOn() throws {
        type("favorite,", on: brie)
        type("favorite,", on: comte)
        type("gi")
        let tag = try #require(book.snapshot.values(ofKind: kind).first)
        book.change { try $0.untick(tag, on: brie) }
        #expect(tags(of: brie).isEmpty)
        #expect(tags(of: comte) == ["favorite"])
        #expect(book.typedTag?.text == "gi")
    }

    // MARK: The keys

    @Test func theArrowsReachTheSuggestionsAndReturnAddsTheOneReached() {
        type("gift idea, gift wrap,", on: comte)
        type("gi")
        #expect(!book.moveAmongSuggestedTags(-1))
        #expect(book.moveAmongSuggestedTags(1))
        #expect(book.moveAmongSuggestedTags(1))
        #expect(book.tagOffer?.chosenByReturn?.name == "gift wrap")
        #expect(!book.moveAmongSuggestedTags(1))
        // The field hands over the same text as Return is pressed.
        type("gi")
        book.addTagByReturn()
        #expect(tags(of: brie) == ["gift wrap"])
        #expect(book.typedTag == nil)
    }

    @Test func returnIsForTheTextAboveTheFirstSuggestionAndAfterANewLetter() {
        type("gift idea,", on: comte)
        type("gi")
        #expect(book.moveAmongSuggestedTags(1))
        #expect(book.moveAmongSuggestedTags(-1))
        #expect(book.tagOffer?.chosenByReturn == nil)

        #expect(book.moveAmongSuggestedTags(1))
        type("gif")
        #expect(book.tagOffer?.chosenByReturn == nil)
        book.addTagByReturn()
        #expect(tags(of: brie) == ["gif"])
    }

    /// The page marks the one reached, and it is what the reader sees as chosen.
    @Test func goingOnTakesTheSuggestionReachedOrElseTheText() {
        type("gift idea,", on: comte)
        type("gi")
        #expect(book.moveAmongSuggestedTags(1))
        book.saveEdits()
        #expect(tags(of: brie) == ["gift idea"])
        #expect(book.typedTag == nil)
        #expect(book.snapshot.values(ofKind: kind).map(\.name) == ["gift idea"])

        type("wrap, gift wrap,", on: comte)
        type("wr")
        #expect(book.moveAmongSuggestedTags(1))
        #expect(book.moveAmongSuggestedTags(-1))
        book.saveEdits()
        #expect(tags(of: brie) == ["gift idea", "wr"])
    }

    /// Its row under the field is for the text, wherever the arrows are.
    @Test func theRowThatAddsTheTextAddsNoSuggestion() {
        type("gift idea,", on: comte)
        type("gi")
        #expect(book.moveAmongSuggestedTags(1))
        #expect(book.addTypedTag().map(\.name) == ["gi"])
        #expect(tags(of: brie) == ["gi"])
    }

    @Test func aLineBreakTypedIntoTheTextIsReturn() {
        type("gift idea,", on: comte)
        type("gi")
        #expect(book.moveAmongSuggestedTags(1))
        type("gi\n")
        #expect(tags(of: brie) == ["gift idea"])
        #expect(book.typedTag == nil)
        #expect(book.snapshot.values(ofKind: kind).map(\.name) == ["gift idea"])

        // Wherever the cursor stands.
        type("winter")
        type("win\nter")
        #expect(tags(of: brie) == ["gift idea", "winter"])

        type("\u{200B}")
        type("\u{200B}\n")
        #expect(book.typedTag?.text == "\u{200B}")
    }

    @Test func aLineBreakInAnEmptyFieldAddsNothingAndIsKnownAsReturn() {
        book.typeTag("\n", ofKind: kind, on: brie)
        #expect(book.typedTag?.isReturnInEmptyField == true)
        #expect(book.addTagsEnded().isEmpty)
        #expect(book.typedTag == nil)
        book.typeTag("gi", ofKind: kind, on: brie)
        book.typeTag("gi\n", ofKind: kind, on: brie)
        #expect(book.typedTag?.isReturnInEmptyField == false)

        // Twice, before the page has taken the first out of the field.
        book.typeTag("gi\n\n", ofKind: kind, on: brie)
        #expect(book.typedTag?.isReturnInEmptyField == true)
        book.addTagsEnded()
        #expect(tags(of: brie) == ["gi"])
        #expect(book.typedTag == nil)
    }

    @Test func returnInAFieldWithOnlyASpaceIsAsInAnEmptyOne() {
        type(" ")
        book.typeTag(" \n", ofKind: kind, on: brie)
        #expect(book.typedTag?.isReturnInEmptyField == true)
        #expect(book.addTagsEnded().isEmpty)
        #expect(book.typedTag == nil)

        // Before the page has taken the tag out of the field.
        book.typeTag("gi, \n", ofKind: kind, on: brie)
        #expect(book.typedTag?.isReturnInEmptyField == true)
        book.addTagsEnded()
        #expect(tags(of: brie) == ["gi"])
        #expect(book.typedTag == nil)

        type(" late")
        book.typeTag(" late\n", ofKind: kind, on: brie)
        #expect(book.typedTag?.isReturnInEmptyField == false)
        book.addTagsEnded()
        #expect(tags(of: brie) == ["gi", "late"])

        // From a keyboard with keys, which puts no line break in the text.
        type(" ")
        #expect(book.addTagByReturn().isEmpty)
        #expect(book.typedTag == nil)
    }

    @Test func returnLeavesATextThatShowsNothing() {
        type("\u{200B}")
        #expect(!book.moveAmongSuggestedTags(1))
        book.addTagByReturn()
        #expect(book.typedTag?.text == "\u{200B}")
    }

    // MARK: What the page says of the text

    private func offer(for text: String) throws -> TagOffer {
        type(text)
        return try #require(book.tagOffer)
    }

    @Test func tagsThatHoldTheTextAndAreNotOnTheCheeseAreSuggested() throws {
        type("big gift, gift idea, holiday,", on: comte)
        type("gift wrap,")
        let offer = try offer(for: "GIFT ")
        #expect(offer.suggestions.map(\.name) == ["big gift", "gift idea"])
        #expect(offer.hiddenCount == 0)
        #expect(offer.whole == .new("GIFT"))
    }

    @Test func aTagOfThatVeryNameComesFirstAndNoneIsMadeNew() throws {
        type("a gift, b gift, c gift, d gift, e gift, gift,", on: comte)
        let offer = try offer(for: "Gift")
        #expect(offer.suggestions.map(\.name) == ["gift", "a gift", "b gift", "c gift", "d gift"])
        #expect(offer.hiddenCount == 1)
        #expect(offer.whole == .suggested)
        // Which is what Return is for, with nothing above it to go to.
        #expect(offer.chosenByReturn?.name == "gift")
        #expect(!book.moveAmongSuggestedTags(-1))
    }

    @Test func aTagTheCheeseHasIsNotOfferedAgain() throws {
        type("Gift,")
        let offer = try offer(for: "gift")
        #expect(offer.suggestions.isEmpty)
        #expect(offer.whole == .onCheese("Gift"))
    }

    @Test func aNameThatShowsNothingIsRefusedInWords() throws {
        type("gift,", on: comte)
        let offer = try offer(for: "\u{200B}")
        #expect(offer.suggestions.isEmpty)
        #expect(offer.whole == .refused(.emptyName))
    }
}
