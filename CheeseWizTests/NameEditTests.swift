import Testing

@testable import CheeseWiz

struct NameEditTests {
    /// Wherever the cursor is, and whatever is selected.
    @Test(arguments: [
        "Camem\nbert", "\nCamembert", "Camembert\n", "Cam\nert", "\n", "Camem\r\nbert",
    ])
    func returnEndsTheTypingAndLeavesTheName(typed: String) {
        let edit = NameEdit(from: "Camembert", to: typed)
        #expect(edit.name == "Camembert")
        #expect(edit.endsTyping)
    }

    @Test(arguments: ["Camembert ", "Camemberts", "Cmembert", "", "Brie"])
    func typingGoesOn(typed: String) {
        let edit = NameEdit(from: "Camembert", to: typed)
        #expect(edit.name == typed)
        #expect(!edit.endsTyping)
    }

    @Test func whatIsPastedIsPutOnOneLine() {
        let pasted = NameEdit(from: "Brie", to: "Brie de\nMeaux\n\nfermier")
        #expect(pasted.name == "Brie de Meaux fermier")
        #expect(!pasted.endsTyping)
        let endingInABreak = NameEdit(from: "", to: "Brie de Meaux\n")
        #expect(endingInABreak.name == "Brie de Meaux")
        #expect(endingInABreak.endsTyping)
    }
}
