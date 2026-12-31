import CheeseWizCore
import SwiftUI

/// What the pickers share: the title with Done, the search field, and under it the list that
/// the field narrows. A sheet on iPhone, a popover on iPad and the Mac.
struct PickerFrame<Row: Hashable, Rows: View>: View {
    let book: OpenBook
    let title: LocalizedStringResource
    let prompt: LocalizedStringResource
    @Binding var typed: String
    let keys: PickerKeys<Row>
    /// Given whether the search field has the cursor.
    @ViewBuilder let rows: (Bool) -> Rows

    /// How much larger the reader's text is than at the standard size.
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    @FocusState private var isTyping: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            // The page has the same rows, and says them aloud, but lies under the sheet.
            TroubleList(book: book).environment(\.announcer, Announcer { _ in })
            VStack(spacing: theme.spacing.gap) {
                heading
                searchField
            }
            // Words that need a second line take it from the list.
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, theme.spacing.pageMargin.width)
            .padding(.top, theme.spacing.pageMargin.height)
            ScrollViewReader { scroll in
                ScrollView {
                    rows(isTyping)
                        .padding(.horizontal, theme.spacing.pageMargin.width)
                        .padding(.vertical, theme.spacing.gap)
                }
                .onChange(of: keys.highlighted) { _, row in
                    if let row { scroll.scrollTo(row) }
                }
            }
        }
        .frame(idealWidth: min(340 * textScale, 520), idealHeight: min(420 * textScale, 640))
        #if os(macOS)
            // On an iPhone on its side the keyboard leaves less than this.
            .frame(minWidth: 280, minHeight: 300)
        #endif
        .background { Rectangle().fill(theme.colors.paper).ignoresSafeArea() }
        .font(theme.fonts.body)
        .foregroundStyle(theme.colors.ink)
        .tint(theme.colors.accent)
        .presentationCompactAdaptation(.sheet)
    }

    private var heading: some View {
        CoverHead(book: book, isShort: true, close: { dismiss() }) {
            Text(title)
                .font(theme.fonts.heading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("picker-title")
        } closer: {
            Button {
                dismiss()
            } label: {
                Text(.pickerDone).touchTarget()
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.colors.accent)
            .accessibilityIdentifier("picker-done")
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").quietText().accessibilityHidden(true)
            TextField(text: $typed, prompt: Text(verbatim: "")) {}
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .focused($isTyping)
                .onSubmit(keys.choose)
                .onArrowKeys(keys.move)
                #if os(iOS)
                    // The arrows go on from the row they have reached.
                    .onReturnKey(if: { keys.isAtReachedRow }, perform: keys.choose)
                #endif
                .accessibilityIdentifier("picker-search")
                .quietPrompt(prompt, isEmpty: typed.isEmpty)
            if !typed.isEmpty {
                Button {
                    typed = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").quietInk().touchTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(.pickerSearchClear))
                .accessibilityIdentifier("picker-search-clear")
            }
        }
        .frame(minHeight: 32)
        .padding(.horizontal, 10)
        .fieldOutline()
    }
}

/// What the arrows and Return do in the search field of a picker: nothing, unless it says.
struct PickerKeys<Row: Hashable> {
    /// The row that Return chooses, which the list keeps in sight.
    var highlighted: Row?
    /// Whether the arrows have reached that row and go on from there.
    var isAtReachedRow = false
    /// Takes the up arrow as -1 and the down arrow as 1. False when there is no row to go to.
    var move: (Int) -> Bool = { _ in false }
    var choose: () -> Void = {}
}
