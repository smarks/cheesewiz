import CheeseWizCore
import SwiftUI

/// Home, and after it Back with the name of where it leads: the two that begin the bar of
/// every screen but Home. Both save what is being typed.
struct WaysOut: ToolbarContent {
    /// Nil in the Mac's Settings window, which is not over the book.
    let home: (() -> Void)?
    /// Nil where there is nothing to go back to.
    let back: WayBack?
    /// Whether the bar is a cheese page's, which has Contents, search and more in it.
    var isAmongMany = false
    @Environment(\.barWidth) private var barWidth
    @Environment(\.hasRoomForSearchBox) private var hasRoomForWords
    // A button in the bar is not told of the sizes for accessibility.
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some ToolbarContent {
        if let home {
            ToolbarItem(placement: .barStart) { HomeButton(action: home) }
        }
        if let back {
            ToolbarItem(placement: .barStart) {
                BackButton(back: back, room: barWidth - widthOfOthers)
            }
        }
    }

    /// What the other buttons and the space around them take of the bar, at the most.
    private var widthOfOthers: CGFloat {
        if !hasRoomForWords { return isAmongMany ? .infinity : 240 }
        if !isAmongMany { return 340 }
        return typeSize.isAccessibilitySize ? 760 : 640
    }
}

extension View {
    /// Home and Back in the bar of a screen that lies over another. They stand in for the
    /// system's own Back, which would come before Home and does not say where it leads.
    func waysOut(home: (() -> Void)?, back: WayBack) -> some View {
        toolbar { WaysOut(home: home, back: back) }
            .navigationBarBackButtonHidden()
    }
}

extension ToolbarItemPlacement {
    /// The left of the bar. Not `navigation` on iOS, which puts what a page has there at the
    /// right for good when the page changes while a screen over it is closed.
    static var barStart: ToolbarItemPlacement {
        #if os(iOS)
            .topBarLeading
        #else
            .navigation
        #endif
    }
}

extension EnvironmentValues {
    /// The width of the window, and so of its bar.
    @Entry var barWidth = CGFloat.infinity
}

private struct HomeButton: View {
    let action: () -> Void
    @Environment(\.hasRoomForSearchBox) private var hasRoomForWords

    var body: some View {
        BarButton(
            title: String(localized: .homeTitle), systemImage: "house",
            showsTitle: hasRoomForWords, action: action
        )
        .accessibilityIdentifier("home-button")
    }
}

/// Shows as much of the name as the bar has room for. iOS would put Home in a menu to make
/// room for a long one.
private struct BackButton: View {
    let back: WayBack
    let room: CGFloat

    var body: some View {
        let showsName = room >= 70
        #if os(macOS)
            // The bar of a window reads the title of a button that shows only its symbol
            // aloud, and not its label.
            let title = showsName ? back.name : String(localized: .backTo(back.name))
        #else
            let title = back.name
        #endif
        BarButton(
            title: title, systemImage: "chevron.backward", showsTitle: showsName,
            greatestWidth: room, action: back.go
        )
        .accessibilityLabel(Text(.backTo(back.name)))
        .help(Text(.backTo(back.name)))
        .accessibilityIdentifier("back-button")
    }
}

/// The head of a sheet, a popover or a cover, which has no bar: Home at the left, and at the
/// right what closes it, which is its Back.
struct CoverHead<Middle: View, Closer: View>: View {
    let book: OpenBook
    var hasHome = true
    /// Whether the middle is a word or two, which has room beside the buttons in any size of
    /// text on a phone on its side. The keyboard leaves no room there for a second line.
    var isShort = false
    let close: () -> Void
    @ViewBuilder let middle: Middle
    @ViewBuilder let closer: Closer
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.theme) private var theme

    var body: some View {
        if typeSize.isAccessibilitySize, !(isShort && height == .compact) {
            VStack(alignment: .leading, spacing: theme.spacing.gap) {
                HStack(spacing: theme.spacing.gap) {
                    home
                    Spacer(minLength: 0)
                    closer
                }
                middle
            }
        } else {
            HStack(spacing: theme.spacing.gap) {
                home
                middle.frame(maxWidth: .infinity, alignment: .leading)
                closer
            }
        }
    }

    @ViewBuilder private var home: some View {
        if hasHome { HomeOnCover(book: book, close: close) }
    }
}

/// Closes what covers the book, and goes Home.
struct HomeOnCover: View {
    let book: OpenBook
    let close: () -> Void

    var body: some View {
        Button(.homeTitle, systemImage: "house") {
            close()
            book.openHome()
        }
        .labelStyle(.iconOnly)
        .buttonStyle(PillButtonStyle())
        .accessibilityIdentifier("home-from-cover")
    }
}

#if os(iOS)
    /// Keeps the swipe that goes back. iOS takes it away from a screen whose bar does not
    /// have the system's own Back.
    struct SwipeBack: UIViewControllerRepresentable {
        func makeUIViewController(context: Context) -> Controller { Controller() }

        func updateUIViewController(_ controller: Controller, context: Context) {}

        /// Lies on the screen under all others, and so is there as long as they are.
        final class Controller: UIViewController, UIGestureRecognizerDelegate {
            override func viewWillAppear(_ animated: Bool) {
                super.viewWillAppear(animated)
                navigationController?.interactivePopGestureRecognizer?.delegate = self
            }

            /// With nothing to go back to, or while a screen still slides in or away, the
            /// swipe would leave the app standing still.
            func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
                guard let navigationController else { return false }
                return navigationController.viewControllers.count > 1
                    && navigationController.transitionCoordinator == nil
            }
        }
    }
#endif
