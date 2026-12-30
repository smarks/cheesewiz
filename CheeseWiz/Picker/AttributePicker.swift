import CheeseWizCore
import SwiftUI

/// The picker of every attribute: the list of its values, and a row that adds what the list
/// lacks.
struct AttributePicker: View {
    @Bindable var picker: ValuePicker
    @Environment(\.announcer) private var announcer

    var body: some View {
        PickerFrame(
            book: picker.book,
            title: picker.kind.label,
            prompt: .pickerSearch,
            typed: $picker.typed,
            keys: PickerKeys(
                highlighted: picker.highlighted,
                isAtReachedRow: picker.isAtReachedRow,
                move: move,
                choose: chooseHighlighted
            )
        ) { isTyping in
            PickerRows(picker: picker, isTyping: isTyping)
        }
        .task(id: picker.typed) { await picker.askMap() }
    }

    /// VoiceOver stays with the search field, and has to be told of the row.
    private func move(_ step: Int) -> Bool {
        picker.moveHighlight(step)
        guard let row = picker.highlighted else { return false }
        announcer.say(picker.wordsWithState(of: row))
        return true
    }

    private func chooseHighlighted() {
        guard let row = picker.highlighted else { return }
        picker.chooseHighlighted()
        // A row that could not be added has no value, and the trouble is said by its own row.
        if let value = picker.value(of: row) {
            announcer.say(picker.wordsWithState(of: .value(value)))
        }
    }
}

/// The list, and under it what the map service has to say.
private struct PickerRows: View {
    let picker: ValuePicker
    /// Return chooses nothing while the cursor is not in the search field.
    let isTyping: Bool

    var body: some View {
        let ticked = picker.ticked
        let rows = picker.rows
        let highlighted = isTyping ? picker.highlighted : nil
        LazyVStack(alignment: .leading, spacing: 0) {
            if let problem = picker.problem {
                Text(problem.reason)
                    .padding(.vertical, 6)
                    .accessibilityIdentifier("picker-problem")
            } else if rows.isEmpty {
                Text(.pickerEmpty).quietInk().padding(.vertical, 6)
            }
            ForEach(rows, id: \.self) { row in
                Button {
                    picker.choose(row)
                } label: {
                    PickerRow(
                        row: row,
                        words: picker.words(of: row),
                        isTicked: isTicked(row, in: ticked)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isAwaited(row))
                .chosenByReturn(row == highlighted)
                .accessibilityAddTraits(isTicked(row, in: ticked) ? .isSelected : [])
                .accessibilityIdentifier(row.identifier)
                PageRule()
            }
            ForEach(mapNotes, id: \.self) { note in
                Text(note).quietText().padding(.vertical, 6)
                    .accessibilityIdentifier("picker-map-note")
            }
        }
    }

    private func isTicked(_ row: ValuePicker.Row, in ticked: Set<AttributeValue>) -> Bool {
        if case .value(let value) = row { ticked.contains(value) } else { false }
    }

    private func isAwaited(_ row: ValuePicker.Row) -> Bool {
        if case .place(let place) = row { picker.awaitedPlaces.contains(place) } else { false }
    }

    private var mapNotes: [String] {
        var notes: [LocalizedStringResource] = picker.unplaced.map {
            .pickerUnplaced($0.name, String(localized: $0.error.reason))
        }
        if picker.asksMap {
            switch picker.mapAnswer {
            case nil: notes.append(.pickerMapLooking)
            case .problem(let error): notes.append(error.reason)
            case .suggestions: break
            }
        }
        return notes.map { String(localized: $0) }
    }
}

private struct PickerRow: View {
    let row: ValuePicker.Row
    let words: String
    let isTicked: Bool
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: theme.spacing.gap) {
            content.frame(maxWidth: .infinity, alignment: .leading)
            if isTicked {
                Image(systemName: "checkmark")
                    .foregroundStyle(theme.colors.accent)
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(6)
        .touchTarget()
    }

    @ViewBuilder private var content: some View {
        switch row {
        case .value: Text(words)
        case .add:
            Label(words, systemImage: "plus").foregroundStyle(theme.colors.accent)
        case .place(let place):
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(place.title)
                    if !place.subtitle.isEmpty { Text(place.subtitle).quietText() }
                    if !isEnabled { Text(.pickerMapLooking).quietText() }
                }
            } icon: {
                Image(systemName: "mappin.and.ellipse")
            }
            .foregroundStyle(theme.colors.accent)
        }
    }
}

extension ValuePicker {
    /// What a row says, in one line.
    fileprivate func words(of row: Row) -> String {
        switch row {
        case .value(let value): value.name
        case .add(let name) where kind.geocodes: String(localized: .pickerAddWithoutPin(name))
        case .add(let name): String(localized: .pickerAdd(name, String(localized: kind.label)))
        case .place(let place): place.name
        }
    }

    /// What VoiceOver says of a row while it stays with the search field.
    fileprivate func wordsWithState(of row: Row) -> String {
        guard case .value(let value) = row else { return words(of: row) }
        return String(
            localized: ticked.contains(value)
                ? .pickerSelected(value.name) : .pickerNotSelected(value.name)
        )
    }

    /// The value that a row is, or has become by being chosen.
    fileprivate func value(of row: Row) -> AttributeValue? {
        switch row {
        case .value(let value): value
        case .add(let name): book.snapshot.value(ofKind: kind, named: name)
        case .place(let place): book.snapshot.value(ofKind: kind, named: place.name)
        }
    }
}

extension ValuePicker.Row {
    /// For UI tests.
    fileprivate var identifier: String {
        switch self {
        case .value: "picker-value"  // not displayed
        case .add: "picker-add"  // not displayed
        case .place: "picker-place"  // not displayed
        }
    }
}
