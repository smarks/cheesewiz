import CheeseWizCore
import SwiftUI

/// A saved text, edited where it stands. At rest it is words on the page, which a touch meant
/// to scroll does not open. The pencil beside it puts the editor in their place, and is then
/// a check mark that ends the typing. Leaving the field in any other way closes it too, and
/// the page saves what was typed.
struct EditedInPlace<Field: TypedField, Editor: View>: View {
    let book: OpenBook
    @Binding var text: String
    let label: LocalizedStringResource
    let prompt: LocalizedStringResource
    var title = FieldTitle.none
    /// The least and the most lines the editor is high. At rest the text has all it needs.
    let lines: ClosedRange<Int>
    /// Whether it takes the whole width, or is no wider than its words.
    var isWide = true
    let identifier: String
    /// The identifier of the record the text is in.
    let record: UUID
    let field: Field
    let focus: FocusState<Field?>.Binding
    /// What is done with the text as the field closes, instead of saving the records.
    var whenClosed: (() -> Void)?
    @ViewBuilder let editor: Editor

    /// From the press of the pencil until the editor has the cursor.
    @State private var isOpening = false
    @Environment(\.fieldAwaitingCursor) private var fieldAwaitingCursor
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        // Read now, and not when something happens to the field: its record can be gone then.
        let words = text
        let isOpen = isOpen
        fieldAndButtons(reading: words)
            .putCursor(in: field, of: focus, when: isOpening)
            .onChange(of: focus.wrappedValue) { _, fieldWithCursor in
                // If it is another field, that one was opened later, and only one is open.
                if fieldWithCursor != nil { isOpening = false }
            }
            .onChange(of: isOpen, initial: true) { wasOpen, isOpen in
                if isOpen {
                    book.textUndos.begin(place, at: words, under: book.screens.count)
                } else if wasOpen {
                    book.textUndos.finish(place, at: words)
                    // Not left to a change of the focus: a field closed before that has said
                    // that it has the cursor changes nothing there.
                    if let whenClosed { whenClosed() } else { book.saveRecords() }
                }
            }
            .savesAtPauses(in: words, of: book)
    }

    private var isOpen: Bool {
        isOpening || focus.wrappedValue == field || fieldAwaitingCursor == AnyHashable(field)
    }

    private var place: TextUndos.Place {
        TextUndos.Place(record: record, field: AnyHashable(field))
    }

    /// The buttons are at the right end of the field's top line: of its title, if that
    /// stands above it, or else of the text. In large text they have a line of their own on
    /// an upright phone, which has no room beside a word. One on its side has no line to spare.
    @ViewBuilder private func fieldAndButtons(reading words: String) -> some View {
        let isNarrow = width == .compact && height != .compact
        if title == .none, !(typeSize.isAccessibilitySize && isNarrow) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                content(reading: words)
                buttons(reading: words)
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                RowOrStack(spacing: 8) {
                    FieldHeading(title: title, words: label)
                    buttons(reading: words).frame(maxWidth: .infinity, alignment: .trailing)
                }
                content(reading: words)
            }
        }
    }

    @ViewBuilder private func content(reading words: String) -> some View {
        let width = isWide ? CGFloat.infinity : nil
        if isOpen {
            // The system's fields do not say how large their text is, so the same words,
            // unseen, give the editor its size. While there are none, the prompt stands there
            // and is seen. The space at the end makes a last, empty line count, and leaves
            // room for the cursor.
            (words.isEmpty ? Text(prompt) : Text(verbatim: "\(words) "))  // not displayed
                .lineLimit(lines)
                .quietInk()
                .opacity(words.isEmpty ? 1 : 0)
                .accessibilityHidden(true)
                .frame(maxWidth: width, alignment: .topLeading)
                .overlay { editor }
                #if os(macOS)
                    .background { CursorAtEnd() }
                #endif
                .outlinedWhileEdited(true)
        } else {
            Group {
                if words.isEmpty { Text(prompt).quietInk() } else { Text(verbatim: words) }
            }
            .multilineTextAlignment(.leading)
            .accessibilityLabel(Text(label))
            .accessibilityValue(words.isEmpty ? Text(prompt) : Text(verbatim: words))
            .accessibilityIdentifier(identifier)
            .frame(maxWidth: width, alignment: .topLeading)
        }
    }

    private func buttons(reading words: String) -> some View {
        FieldButtons(
            field: String(localized: field.label).localizedLowercase,
            identifier: identifier,
            isOpen: isOpen,
            undo: book.textUndos.offer(place, at: words)
        ) {
            let isEnding = isOpen
            isOpening = !isEnding
            if isEnding { focus.wrappedValue = nil }
        } putBack: {
            guard let other = book.textUndos.take(place, at: words) else { return }
            text = other
            book.saveRecords()
        }
    }
}

/// How the name of a field stands above it on the page.
enum FieldTitle {
    /// Not at all: it is beside the field, or the page says enough without it.
    case none
    case small
    case heading
}

private struct FieldHeading: View {
    let title: FieldTitle
    let words: LocalizedStringResource
    @Environment(\.theme) private var theme

    var body: some View {
        switch title {
        case .none: EmptyView()
        // The field itself has it for VoiceOver.
        case .small: Text(words).quietText().accessibilityHidden(true)
        case .heading:
            Text(words).font(theme.fonts.heading).accessibilityAddTraits(.isHeader)
        }
    }
}

/// The pencil of a field, or the check mark it is while the field is open, and before it
/// Undo or Redo. That one is there only while it has something to put back, in a place kept
/// free for it, so that nothing moves as it comes.
private struct FieldButtons: View {
    /// The name of the field, as it stands in a sentence.
    let field: String
    let identifier: String
    let isOpen: Bool
    let undo: TextUndo.Offer?
    let openOrClose: () -> Void
    let putBack: () -> Void

    @State private var isInSight = true

    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                Image(systemName: "pencil").smallSymbol().hidden()
                if let undo {
                    Button(action: putBack) {
                        Image(
                            systemName: undo.isRedo ? "arrow.uturn.forward" : "arrow.uturn.backward"
                        )
                        .smallSymbol()
                    }
                    .accessibilityLabel(
                        Text(undo.isRedo ? .editingRedo(field) : .editingUndo(field)))
                    .accessibilityIdentifier("\(undo.isRedo ? "redo" : "undo")-\(identifier)")
                }
            }
            Button(action: openOrClose) {
                Image(systemName: isOpen ? "checkmark" : "pencil").smallSymbol(isFilled: isOpen)
            }
            .accessibilityLabel(Text(isOpen ? .editingDone(field) : .editingBegin(field)))
            .accessibilityIdentifier("\(isOpen ? "finish" : "edit")-\(identifier)")
            .onGeometryChange(for: Bool.self) { button in
                guard let page = button.bounds(of: .scrollView) else { return true }
                return page.contains(CGPoint(x: page.midX, y: button.size.height / 2))
            } action: {
                isInSight = $0
            }
            .preference(key: CheckMarkInSight.self, value: isOpen && isInSight)
        }
        .buttonStyle(.plain)
    }
}

/// Whether the check mark beside the open field can be seen on the page.
struct CheckMarkInSight: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = nextValue() || value }
}
