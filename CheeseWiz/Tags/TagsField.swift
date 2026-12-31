import CheeseWizCore
import SwiftUI

/// The tags of a cheese, and the field that adds one. The plus after the last tag opens it:
/// on a narrow page on a line of its own, elsewhere in the place of the plus. When the typing
/// ends with nothing in the field, the plus is back.
struct TagsField: View {
    let book: OpenBook
    let cheese: Cheese
    let row: CheeseValues.OfKind
    let focus: FocusState<CheesePageField?>.Binding

    /// From the press of the plus until the field has the cursor.
    @State private var isOpening = false
    /// From the Return that ended the typing until the field has the cursor anew. `FocusState`
    /// can go on saying that the field has it.
    @State private var isEndedByReturn = false
    @ScaledMetric(relativeTo: .body) private var entryWidth: CGFloat = 160
    @Environment(\.announcer) private var announcer
    @Environment(\.fieldAwaitingCursor) private var fieldAwaitingCursor
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            ValueRow(kind: row.kind) { alignment in
                ChipLines(alignment: alignment) {
                    ForEach(row.values) { tag in
                        TagChip(book: book, cheese: cheese, tag: tag)
                    }
                    if !isOpen {
                        opener
                    } else if width != .compact {
                        entry.frame(width: entryWidth)
                            // As tall as the plus was, so that nothing below it moves.
                            #if os(iOS)
                                .frame(minHeight: FingerTall.height)
                            #endif
                    }
                }
            }
            // As tall as the rows above it. It has no shape to be pressed in: that would pass
            // for the shape of the plus, when it is alone in the row.
            #if os(iOS)
                .frame(minHeight: FingerTall.height)
            #endif
            if offer != nil || (isOpen && width == .compact) {
                VStack(alignment: .leading, spacing: theme.spacing.gap) {
                    if width == .compact { entry.padding(10).fieldOutline() }
                    if let offer {
                        TagOffers(
                            book: book,
                            cheese: cheese,
                            offer: offer,
                            isTyping: focus.wrappedValue == .tags
                        )
                    }
                }
                .id(TagTypingInSight.place)
            }
        }
        .putCursor(in: .tags, of: focus, when: isOpening)
        .onChange(of: focus.wrappedValue) { _, field in
            if field == .tags { (isOpening, isEndedByReturn) = (false, false) }
        }
        // Not as the text is set: a field given another text than it has just taken goes
        // on showing its own. An input method may yet make other letters of its text.
        .onChange(of: typed?.text) {
            if !InputMethod.isComposing { addEnded() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(row.kind.label))
        .accessibilityIdentifier("values-\(row.kind.key)")
    }

    private var typed: TypedTag? {
        book.typedTag.flatMap { $0.cheese == cheese && $0.kind == row.kind ? $0 : nil }
    }

    /// What was typed and is no tag yet keeps the field open when the keyboard is put away.
    private var isOpen: Bool {
        isOpening || focus.wrappedValue == .tags || typed != nil
            || fieldAwaitingCursor == AnyHashable(CheesePageField.tags)
    }

    private var offer: TagOffer? { typed == nil ? nil : book.tagOffer }

    private var opener: some View {
        Button {
            isOpening = true
        } label: {
            Image(systemName: "plus").smallSymbol()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(.tagsAdd))
        .accessibilityIdentifier("open-tag-field")
    }

    private var entry: some View {
        field
            .textFieldStyle(.plain)
            .focused(focus, equals: .tags)
            .onArrowKeys(move)
            .accessibilityIdentifier("tag-field")
            .quietPrompt(.tagsAdd, isEmpty: typed == nil)
    }

    #if os(iOS)
        /// Vertical, so that Return on the screen's keyboard is a line break in the text. It
        /// takes the cursor out of a field of one line, and the keyboard goes and comes back:
        /// letters typed meanwhile are lost, and touches meant for the keys reach the page.
        private var field: some View {
            TextField(text: text, prompt: Text(verbatim: ""), axis: .vertical) {}
                .lineLimit(1...2)
                .onReturnKey(perform: addTyped)
                // As that keyboard is taken away the field can hear Return let go once more, and
                // gives up the cursor. It is to have it back unless Return ended the typing.
                .onSubmit {
                    if focus.wrappedValue == .tags, !isEndedByReturn { focus.wrappedValue = .tags }
                }
        }
    #else
        private var field: some View {
            TextField(text: text, prompt: Text(verbatim: "")) {}.onSubmit(addTyped)
        }
    #endif

    private var text: Binding<String> {
        Binding {
            typed?.text ?? ""
        } set: { text in
            book.typeTag(text, ofKind: row.kind, on: cheese)
        }
    }

    /// What a comma ends, or Return where that is a line break.
    private func addEnded() {
        if typed?.isReturnInEmptyField == true { endTyping() }
        announcer.say(added: book.addTagsEnded())
    }

    /// Return adds the tag and leaves the field open for the next. In a field that is empty,
    /// or has only a space, it ends the typing.
    private func addTyped() {
        let endsTyping = typed?.isBlank ?? true
        announcer.say(added: book.addTagByReturn())
        if endsTyping {
            endTyping()
        } else {
            isEndedByReturn = false
            focus.wrappedValue = .tags
        }
    }

    private func endTyping() {
        isEndedByReturn = true
        focus.wrappedValue = nil
    }

    /// VoiceOver stays with the field, and has to be told what Return is now for.
    private func move(_ step: Int) -> Bool {
        guard book.moveAmongSuggestedTags(step), let typed else { return false }
        if let tag = book.tagOffer?.chosenByReturn {
            let row = [tag.name, String(localized: .tagsExisting)]
            announcer.say(row.formatted(.list(type: .and, width: .narrow)))
        } else {
            announcer.say(typed.text)
        }
        return true
    }
}

extension Announcer {
    /// The field is empty again as a tag is added, and the row that was pressed is gone.
    @MainActor
    fileprivate func say(added tags: [AttributeValue]) {
        guard !tags.isEmpty else { return }
        say(String(localized: .tagsOnCheeseNow(tags.map(\.name).inOneLine)))
    }
}

/// Keeps the tags field, and what it offers for the text being typed, in sight on a page that
/// scrolls. They would otherwise end up behind the keyboard or below the foot of the window.
/// With a text on a narrow page the field is kept at the top, since in large text the two are
/// taller than the room above the keyboard.
struct TagTypingInSight: ViewModifier {
    let book: OpenBook
    /// Whether the tags field has the cursor.
    let isTyping: Bool
    /// Not from when the reader scrolls the page until they type the next letter.
    @State private var isKept = false
    /// SwiftUI leaves out a call for a value that has changed before since the screen was
    /// last drawn, as when a busy phone catches up with several letters at once. What the
    /// calls that do come have done is therefore done again at the next drawing.
    @State private var awaitsDrawing = false
    @Environment(\.horizontalSizeClass) private var width

    fileprivate static let place = "tag-typing"  // not displayed

    func body(content: Content) -> some View {
        ScrollViewReader { page in
            content
                #if os(iOS)
                    .environment(\.keepsCursorInSight, !isTyping)
                #endif
                .onChange(of: isTyping) { start(on: page) }
                .onChange(of: book.typedTag?.text) { start(on: page) }
                // The keyboard and the rows come when they come, and a page that is still as
                // long as the screen cannot be scrolled as far as it will have to be.
                .onScrollGeometryChange(for: Room.self, of: Room.init) { _, _ in
                    keepInSight(on: page)
                }
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting { isKept = false }
                }
                .background {
                    if awaitsDrawing {
                        TimelineView(.animation) { drawing in
                            Rectangle().hidden().onChange(of: drawing.date) {
                                bringInSight(on: page)
                                awaitsDrawing = false
                            }
                        }
                    }
                }
        }
    }

    private func start(on page: ScrollViewProxy) {
        isKept = isTyping
        keepInSight(on: page)
    }

    private func keepInSight(on page: ScrollViewProxy) {
        bringInSight(on: page)
        awaitsDrawing = isKept
    }

    private func bringInSight(on page: ScrollViewProxy) {
        guard isKept else { return }
        let isAtTop = width == .compact && book.typedTag != nil
        page.scrollTo(Self.place, anchor: isAtTop ? .top : nil)
    }

    /// What the page has to scroll and to scroll in. How far it is scrolled is left out:
    /// VoiceOver takes a page to other parts of it while a field keeps the cursor.
    private struct Room: Equatable {
        let content: CGSize
        let container: CGSize
        let insets: EdgeInsets

        init(_ page: ScrollGeometry) {
            content = page.contentSize
            container = page.containerSize
            insets = page.contentInsets
        }
    }
}

/// A tag on the cheese: its name, which opens Contents there, and a × that takes it off.
private struct TagChip: View {
    let book: OpenBook
    let cheese: Cheese
    let tag: AttributeValue

    var body: some View {
        HStack(spacing: 0) {
            Button {
                book.openContents(at: tag)
            } label: {
                Text(tag.name)
                    .multilineTextAlignment(.leading)
                    .padding(.leading, 10)
                    .padding(.vertical, 3)
                    .chipTarget()
            }
            .accessibilityHint(Text(.tagsOpenContents))
            .accessibilityIdentifier("tag")
            Button {
                book.change { try $0.untick(tag, on: cheese) }
            } label: {
                Image(systemName: "xmark")
                    .imageScale(.small)
                    .padding(.horizontal, 8)
                    .chipTarget()
            }
            .accessibilityLabel(Text(.tagsRemove(tag.name)))
            .accessibilityIdentifier("remove-tag")
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
        .chip()
        #if os(iOS)
            .frame(minHeight: FingerTall.height)
        #endif
    }
}

extension View {
    /// Half of a chip, as tall as the whole and pressed as a touch target is. The chip is
    /// drawn no taller than one that is not pressed.
    fileprivate func chipTarget() -> some View {
        #if os(iOS)
            frame(minWidth: FingerTall.height, maxHeight: .infinity).contentShape(FingerTall())
        #else
            frame(maxHeight: .infinity).contentShape(.rect)
        #endif
    }
}

#if os(iOS)
    /// Goes past what it is the shape of, above and below, as far as a finger needs.
    private struct FingerTall: Shape {
        static let height: CGFloat = 44

        func path(in bounds: CGRect) -> Path {
            Path(bounds.insetBy(dx: 0, dy: min(0, (bounds.height - Self.height) / 2)))
        }
    }
#endif

/// Under the field: the book's tags that hold the text, and what the text itself would add.
private struct TagOffers: View {
    let book: OpenBook
    let cheese: Cheese
    let offer: TagOffer
    /// Return chooses nothing here while the cursor is not in the field.
    let isTyping: Bool
    @Environment(\.announcer) private var announcer
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(offer.suggestions) { tag in
                Button {
                    announcer.say(added: book.addSuggestedTag(tag, to: cheese))
                } label: {
                    RowOrStack(spacing: 6) {
                        Text(tag.name).foregroundStyle(theme.colors.accent)
                        Text(.tagsExisting).quietText()
                    }
                    .offered()
                }
                .chosenByReturn(isTyping && tag == offer.chosenByReturn)
                .accessibilityIdentifier("suggested-tag")
            }
            if offer.hiddenCount > 0 {
                Text(.tagsMore(offer.hiddenCount)).quietText().offered()
            }
            switch offer.whole {
            case .new(let name):
                Button {
                    announcer.say(added: book.addTypedTag())
                } label: {
                    Label(.tagsAddNew(name), systemImage: "plus")
                        .foregroundStyle(theme.colors.accent)
                        .offered()
                }
                .chosenByReturn(isTyping && offer.chosenByReturn == nil)
                .accessibilityIdentifier("add-new-tag")
            case .suggested: EmptyView()
            case .onCheese(let name): Text(.tagsOnCheese(name)).quietText().offered()
            case .refused(let error):
                Text(error.reason).offered().accessibilityIdentifier("tag-problem")
            }
        }
        .buttonStyle(.plain)
        .multilineTextAlignment(.leading)
        .padding(4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fieldOutline()
    }
}

extension View {
    /// One line of what is offered, with the room that its highlight fills.
    fileprivate func offered() -> some View {
        frame(maxWidth: .infinity, alignment: .leading).padding(6).touchTarget()
    }
}
