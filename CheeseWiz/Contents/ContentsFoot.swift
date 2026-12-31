import CheeseWizCore
import SwiftUI

/// The foot of Contents: what its marks mean, and the ways to Deleted and to Settings.
struct ContentsFoot: View {
    let book: OpenBook
    @Environment(\.theme) private var theme

    var body: some View {
        let deletedCount = book.snapshot.deletedCount
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            PageRule()
            // The Atlas has no marks.
            if !book.snapshot.cheeses.isEmpty, book.contentsLayout == .list { keyToMarks }
            FlowLayout {
                Button(.contentsDeleted(deletedCount)) { book.open(.deleted) }
                    .buttonStyle(PillButtonStyle())
                    .disabled(deletedCount == 0)
                    .accessibilityIdentifier("deleted-button")
                if deletedCount == 0 { Text(.deletedNone).quietText() }
                #if os(iOS)
                    // The Mac has its own window for them.
                    Button(.settingsTitle) { book.open(.settings) }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("settings-button")
                #endif
            }
        }
    }

    private var keyToMarks: some View {
        FlowLayout(spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                ContentsMark.unrated
                Text(.contentsUnrated)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                ContentsMark.made
                Text(.contentsMade)
            }
            if book.lastPage != nil { Text(.contentsKeyLastPage) }
        }
        .quietText()
        // Every entry says these in words.
        .accessibilityHidden(true)
    }
}
