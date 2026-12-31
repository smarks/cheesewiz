import CheeseWizCore
import SwiftUI

/// The whole window: the open book at the place the reader is at, or why it will not open.
struct BookRoot: View {
    let opener: BookOpener
    @State private var width = CGFloat.infinity
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationStack(path: screens) {
            Group {
                switch opener.state {
                case .open(let book): OpenBookView(book: book)
                case .unreadable(let error):
                    UnreadableBookPage(error: error, tryAgain: opener.tryAgain)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationDestination(for: Screen.self) { screen in
                if let book { OpenScreenView(book: book, screen: screen) }
            }
            // Behind the keyboard too, which lets what is under its edges show.
            .background { Rectangle().fill(theme.colors.paper).ignoresSafeArea() }
            #if os(iOS)
                .background { SwipeBack() }
            #endif
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .environment(\.barWidth, width)
        #if os(macOS)
            // Behind the screens too, or the first field of one that opens gets the keys.
            .background { OpeningFocus() }
        #endif
        .font(theme.fonts.body)
        .foregroundStyle(theme.colors.ink)
        .tint(theme.colors.accent)
    }

    private var book: OpenBook? {
        if case .open(let book) = opener.state { book } else { nil }
    }

    private var screens: Binding<[Screen]> {
        Binding { book?.screens ?? [] } set: { book?.screens = $0 }
    }
}

/// A screen on top of the place, under the same rows of trouble and on the same paper.
private struct OpenScreenView: View {
    let book: OpenBook
    let screen: Screen
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            TroubleList(book: book)
            ScreenView(book: book, screen: screen)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { Rectangle().fill(theme.colors.paper).ignoresSafeArea() }
        .waysOut(home: book.openHome, back: book.wayBack(from: screen))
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
            case .home: HomePage(book: book)
            case .page(let cheese):
                // A page of its own for each cheese: scrolled to the top, no field in use.
                CheesePage(book: book, cheese: cheese).id(cheese.recordIdentifier)
            case .contents: ContentsPage(book: book)
            }
        }
        #if os(iOS)
            .toolbarBackground(theme.colors.paper, for: .navigationBar)
            .onChange(of: scenePhase) {
                switch scenePhase {
                case .background: book.saveEdits()
                case .inactive: book.saveRecords()
                default: break
                }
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
            case .home: Text(verbatim: Bundle.main.displayName)
            case .page, .contents: Text(verbatim: book.place.title)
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

extension Bundle {
    /// The app's name, which is one line of the build's configuration.
    var displayName: String {
        infoDictionary?["CFBundleDisplayName"] as? String ?? ""  // not displayed
    }
}

extension Cheese {
    /// The name, or words to stand in for one not given yet.
    var displayName: String {
        hasNameToShow ? name : String(localized: .cheeseUnnamed)
    }
}
