import CheeseWizCore
import SwiftUI

/// The whole window: the open book at the place the reader is at, or why it will not open.
struct BookRoot: View {
    let opener: BookOpener
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationStack {
            Group {
                switch opener.state {
                case .open(let book): OpenBookView(book: book)
                case .unreadable(let error):
                    UnreadableBookPage(error: error, tryAgain: opener.tryAgain)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Behind the keyboard too, which lets what is under its edges show.
            .background { Rectangle().fill(theme.colors.paper).ignoresSafeArea() }
            #if os(macOS)
                .background { OpeningFocus() }
            #endif
        }
        .font(theme.fonts.body)
        .foregroundStyle(theme.colors.ink)
        .tint(theme.colors.accent)
    }
}

private struct OpenBookView: View {
    let book: OpenBook
    @Environment(\.theme) private var theme
    #if os(iOS)
        @Environment(\.scenePhase) private var scenePhase
    #endif

    var body: some View {
        VStack(spacing: 0) {
            TroubleList(book: book)
            switch book.place {
            case .page(let cheese):
                // A page of its own for each cheese: scrolled to the top, no field in use.
                CheesePage(book: book, cheese: cheese).id(cheese.recordIdentifier)
            case .contents: ContentsPage(book: book)
            }
        }
        #if os(iOS)
            .toolbarBackground(theme.colors.paper, for: .navigationBar)
            .onChange(of: scenePhase) {
                if scenePhase != .active { book.saveEdits() }
            }
        #else
            .toolbarBackground(theme.colors.paper, for: .windowToolbar)
            .navigationTitle(windowTitle)
            .toolbar(removing: .title)
        #endif
    }

    #if os(macOS)
        private var windowTitle: Text {
            switch book.place {
            case .page(let cheese): Text(cheese.displayName)
            case .contents: Text(.contentsTitle)
            }
        }
    #endif
}

/// Shown in place of the book when it will not open.
struct UnreadableBookPage: View {
    let error: any Error
    let tryAgain: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                Text(.unreadableTitle)
                    .font(theme.fonts.title)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("page-title")
                PageRule()
                Text(.unreadableBody)
                Text(error.reasonInWords).quietText()
                Button(.troubleRetry, action: tryAgain).buttonStyle(PillButtonStyle())
            }
            .pageColumn()
        }
    }
}

extension Cheese {
    /// The name, or words to stand in for one not given yet.
    var displayName: String {
        hasNameToShow ? name : String(localized: .cheeseUnnamed)
    }
}
