import SwiftUI

/// Text edited where it stands. The system's fields do not say how large their text is,
/// so the same words, unseen, give the editor its size; while there are none, the prompt
/// stands there and is seen.
struct EditedInPlace<Editor: View>: View {
    let text: String
    let prompt: LocalizedStringResource
    let lines: ClosedRange<Int>
    @ViewBuilder let editor: Editor

    var body: some View {
        words
            .lineLimit(lines)
            .quietInk()
            .opacity(text.isEmpty ? 1 : 0)
            .accessibilityHidden(true)
            .overlay { editor }
    }

    /// The space at the end makes a last, empty line count, and leaves room for the cursor.
    private var words: Text {
        text.isEmpty ? Text(prompt) : Text(verbatim: "\(text) ")  // not displayed
    }
}
