import CheeseWizCore
import SwiftUI

/// A field of a screen, told from the others there by what `FocusState` holds.
protocol TypedField: Hashable {
    /// What is typed in it, which the button that ends the typing names.
    var label: LocalizedStringResource { get }
}

extension View {
    /// Saves when a field of the page is left, and on iOS gives the page a way to end the
    /// typing that is always in sight.
    func typing<Field: TypedField>(
        in focus: FocusState<Field?>.Binding,
        of book: OpenBook
    ) -> some View {
        modifier(PageTyping(book: book, focus: focus))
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

/// Whether the bar has to have the check mark that ends the typing: a field is open, and its
/// own is out of sight, or it has none, like the tags.
struct CheckMarkInBar {
    var fieldHasItsOwnInSight = false

    func isNeeded(by field: (some TypedField)?) -> Bool { field != nil && !fieldHasItsOwnInSight }
}

private struct PageTyping<Field: TypedField>: ViewModifier {
    let book: OpenBook
    let focus: FocusState<Field?>.Binding
    @State private var checkMarkInBar = CheckMarkInBar()

    func body(content: Content) -> some View {
        content
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: focus.wrappedValue) { left, _ in
                if left != nil { book.saveEdits() }
            }
            .endsTyping(in: focus, whenAScreenOpensIn: book)
            #if os(iOS)
                .onPreferenceChange(CheckMarkInSight.self) {
                    checkMarkInBar.fieldHasItsOwnInSight = $0
                }
                .toolbar {
                    if checkMarkInBar.isNeeded(by: focus.wrappedValue) { EditingDone(focus: focus) }
                }
            #endif
    }
}

#if os(iOS)
    /// The check mark of the open field, in the bar above the page, for when the field's own
    /// is out of sight: a long text pushes it off the screen, and the tags have none. It is
    /// not at the foot, where an iPad with a keyboard of its own attached puts a button of
    /// the keyboard's.
    struct EditingDone<Field: TypedField>: ToolbarContent {
        let focus: FocusState<Field?>.Binding
        @Environment(\.theme) private var theme

        var body: some ToolbarContent {
            if let field = focus.wrappedValue {
                if #available(iOS 26, *) {
                    // Or it shares one capsule with a button that the page has there, and
                    // the two look like one.
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    let label = String(localized: field.label).localizedLowercase
                    Button(.editingDone(label), systemImage: "checkmark") {
                        focus.wrappedValue = nil
                    }
                    .tint(theme.colors.accent)
                        .accessibilityIdentifier("editing-done")
                }
            }
        }
    }
#endif
