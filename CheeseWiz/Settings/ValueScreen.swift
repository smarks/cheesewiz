import CheeseWizCore
import SwiftUI

/// One value of a list: its name, changed where it stands, how many cheeses use it, and the
/// two ways to be rid of it.
struct ValueScreen: View {
    private enum Field { case name }

    @State var editor: ValueEditor
    /// Asks, on the screen that the reader goes back to, what leaving this one raised.
    let askAfterLeaving: (Question) -> Void
    @State private var isMerging = false
    @FocusState private var focus: Field?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            // The screen of a value just deleted is still sliding away, and a record that is
            // gone cannot be read.
            if !editor.isDeleted { page }
        }
        .onSettingsPaper(of: editor.book, over: editor.kind.label) {
            // The question whether to merge two values could not be asked from Home.
            editor.commitName()
            return editor.question == nil
        }
        .onChange(of: focus) { if focus == nil { editor.commitName() } }
        .onAppear {
            editor.book.takeTypedName = { [weak editor = editor] in editor?.saveTypedName() }
        }
        .onDisappear {
            if !editor.commitName(), let question = editor.question { askAfterLeaving(question) }
        }
        .onChange(of: editor.isDeleted) { dismiss() }
        .asks($editor.question)
        .sheet(isPresented: $isMerging) { MergeSheet(editor: editor) }
    }

    @ViewBuilder private var page: some View {
        let isAlone = editor.others().isEmpty
        let count = editor.pageCount
        SettingsPage(title: Text(editor.value.name), showsTitle: false) {
            Text(editor.kind.label).quietText()
            NameField(
                name: $editor.typedName,
                prompt: .pageNameLabel,
                field: .name,
                focus: $focus,
                identifier: "value-name"  // not displayed
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(theme.spacing.gap)
            .fieldOutline()
            // The field itself is no wider than its words.
            .contentShape(.rect)
            .onTapGesture { focus = .name }
            if let problem = editor.nameProblem {
                Text(problem).quietText().accessibilityIdentifier("value-name-problem")
            }
            Text(count == 0 ? .settingsValueUnused : .settingsValueUsed(count))
                .accessibilityIdentifier("value-use")
            PageRule()
            FlowLayout(spacing: theme.spacing.gap) {
                Button(.settingsValueMerge) {
                    // Or it is back when the sheet has gone.
                    focus = nil
                    isMerging = editor.commitName()
                }
                    .disabled(isAlone)
                    .accessibilityIdentifier("merge-value")
                Button(.settingsValueDelete, action: editor.askToDelete)
                    .accessibilityIdentifier("delete-value")
            }
            .buttonStyle(PillButtonStyle())
            if isAlone { Text(.settingsValueMergeAlone).quietText() }
        }
    }
}

/// The other values of the list, to choose the one that is kept.
private struct MergeSheet: View {
    let editor: ValueEditor
    @State private var typed = ""
    @State private var question: Question?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        let values = editor.others(matching: typed)
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            CoverHead(
                book: editor.book, hasHome: SettingsPlacement.isOverTheBook, close: { dismiss() }
            ) {
                Text(.settingsMergeChoose(editor.value.name))
                    .font(theme.fonts.heading)
                    .accessibilityAddTraits(.isHeader)
            } closer: {
                Button(.cancel) { dismiss() }
                    .buttonStyle(PillButtonStyle())
                    .accessibilityIdentifier("merge-cancel")
            }
            SettingsField(text: $typed, prompt: .settingsMergeSearch)
                .accessibilityIdentifier("merge-search")
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if values.isEmpty { Text(.settingsMergeNone).quietInk() }
                    ForEach(values) { value in
                        Button {
                            question = editor.questionOfMerging(into: value)
                        } label: {
                            Text(value.name)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 6)
                                .touchTarget()
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("merge-into")
                        PageRule()
                    }
                }
            }
        }
        .padding(theme.spacing.pageMargin.width)
        .frame(minWidth: 280, idealWidth: 380, minHeight: 300, idealHeight: 460)
        .background { Rectangle().fill(theme.colors.paper).ignoresSafeArea() }
        .font(theme.fonts.body)
        .foregroundStyle(theme.colors.ink)
        .tint(theme.colors.accent)
        .asks($question)
        .onChange(of: editor.value) { dismiss() }
    }
}
