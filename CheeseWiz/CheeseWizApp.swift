import CheeseWizCore
import SwiftUI

@main
struct CheeseWizApp: App {
    #if os(macOS)
        static let windowIdentifier = "book"  // not displayed
        @NSApplicationDelegateAdaptor private var saveGuard: SaveGuard
        @Environment(\.openWindow) private var openWindow
        private let undoNotice = UndoNotice()
    #endif
    @State private var opener = BookOpener.atLaunch

    var body: some Scene {
        // One window, because the app has one book, open at one page. On iPad that is a
        // line of Config/iOS-Info.plist.
        #if os(macOS)
            Window(Text(.windowBook), id: Self.windowIdentifier) {
                BookRoot(opener: opener)
                    .onAppear {
                        saveGuard.showWindow = { openWindow(id: Self.windowIdentifier) }
                    }
            }
            // Just wide enough for a whole page.
            .defaultSize(width: Theme.notebook.spacing.pageWidth, height: 860)
        #else
            WindowGroup {
                BookRoot(opener: opener)
            }
        #endif
    }
}
