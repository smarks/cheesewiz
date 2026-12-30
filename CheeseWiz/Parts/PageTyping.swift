import SwiftUI

extension View {
    /// Saves when a field of the page is left, and on iOS gives the page a way to end the
    /// typing.
    func typing<Field: Hashable>(
        in focus: FocusState<Field?>.Binding,
        of book: OpenBook
    ) -> some View {
        scrollDismissesKeyboard(.interactively)
            .onChange(of: focus.wrappedValue) { left, _ in
                if left != nil { book.saveEdits() }
            }
            .endsTyping(in: focus, whenAScreenOpensIn: book)
            #if os(iOS)
                .toolbar { EditingDone(focus: focus) }
            #endif
    }

    /// Takes the cursor out of a page that a screen opens over. Left in, it would come back
    /// with the page, and the keyboard with it. What was typed is saved already: opening a
    /// screen does that first.
    func endsTyping<Field: Hashable>(
        in focus: FocusState<Field?>.Binding,
        whenAScreenOpensIn book: OpenBook
    ) -> some View {
        onChange(of: book.screens.count) { before, now in
            if now > before { focus.wrappedValue = nil }
        }
    }
}

#if os(iOS)
    /// Ends the typing, while a field has the cursor. A long text takes Return as a new
    /// line, so typing needs another way to end. It is in the bar above the page because
    /// with a keyboard of its own attached, an iPad puts a button of the keyboard's over
    /// what is at the foot.
    struct EditingDone<Field: Hashable>: ToolbarContent {
        let focus: FocusState<Field?>.Binding

        var body: some ToolbarContent {
            if focus.wrappedValue != nil {
                if #available(iOS 26, *) {
                    // Or it shares one capsule with a button that the page has there, and
                    // the two look like one.
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(.editingDone) { focus.wrappedValue = nil }
                        .accessibilityIdentifier("editing-done")
                }
            }
        }
    }
#endif
