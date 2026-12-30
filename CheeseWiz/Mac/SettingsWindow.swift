#if os(macOS)
    import CheeseWizCore
    import SwiftUI

    /// The Mac's Settings window: the screen that iPhone and iPad open from a page.
    struct SettingsWindow: View {
        let opener: BookOpener
        @Environment(\.theme) private var theme

        var body: some View {
            NavigationStack {
                VStack(spacing: 0) {
                    switch opener.state {
                    case .open(let book):
                        TroubleList(book: book)
                        SettingsScreen(book: book)
                    case .unreadable(let error):
                        UnreadableBookPage(error: error, tryAgain: opener.tryAgain)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { Rectangle().fill(theme.colors.paper).ignoresSafeArea() }
            }
            .toolbarBackground(theme.colors.paper, for: .windowToolbar)
            .font(theme.fonts.body)
            .foregroundStyle(theme.colors.ink)
            .tint(theme.colors.accent)
            .frame(minWidth: 420, maxWidth: .infinity, minHeight: 420, maxHeight: .infinity)
        }
    }
#endif
