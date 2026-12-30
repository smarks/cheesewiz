import CheeseWizCore
import SwiftUI

/// The starter cheeses that are not in the book, to bring back one or all.
struct StarterCheesesScreen: View {
    let book: OpenBook
    /// Read once, when the page opens.
    @State private var starters: Result<StarterCheeses, any Error>?
    @Environment(\.theme) private var theme

    var body: some View {
        SettingsPage(title: Text(.settingsStarters)) {
            switch starters {
            case .success(let starters): list(starters)
            case .failure(let error): UnreadPart(error: error)
            case nil: EmptyView()
            }
        }
        .onSettingsPaper(of: book)
        .onAppear { starters = Result { try StarterCheeses(book: book) } }
    }

    @ViewBuilder
    private func list(_ starters: StarterCheeses) -> some View {
        let missing = starters.missing
        Text(missing.isEmpty ? .settingsStartersNone : .settingsStartersAbout)
            .accessibilityIdentifier("starters-about")
        Button(.settingsStartersRestoreAll, action: starters.restoreAll)
            .buttonStyle(PillButtonStyle())
            .disabled(missing.isEmpty)
            .accessibilityIdentifier("restore-all")
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(missing) { cheese in
                PageRule()
                RowOrStack(spacing: theme.spacing.gap) {
                    Text(cheese.name).frame(maxWidth: .infinity, alignment: .leading)
                    Button(.settingsStartersRestore) { starters.restore(cheese) }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityLabel(Text(.settingsStartersRestoreNamed(cheese.name)))
                        .accessibilityIdentifier("restore")
                }
                .padding(.vertical, 6)
            }
        }
    }
}

/// The starter cheeses, held against the book.
@MainActor
struct StarterCheeses {
    let book: OpenBook
    /// Nil for a book that is to stay without starter cheeses, as some made for tests are.
    private let content: StarterContent?

    init(book: OpenBook) throws {
        self.book = book
        content = try book.starterContent?()
    }

    var missing: [StarterCheese] {
        content.map(book.snapshot.missingStarterCheeses) ?? []
    }

    func restore(_ cheese: StarterCheese) {
        guard let content else { return }
        book.change { try $0.restoreStarterCheeses([cheese], from: content) }
    }

    func restoreAll() {
        guard let content else { return }
        book.change { try $0.addStarterCheeses(from: content) }
    }
}
