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
    @State private var themeSetting = ThemeSetting.atLaunch

    #if DEBUG && os(iOS)
        /// Without the system's animations where a UI test asks for that, which `launch` in
        /// `BookTestCase` gives the reason for.
        init() {
            if ProcessInfo.processInfo.arguments.contains("-withoutAnimations") {  // not displayed
                UIView.setAnimationsEnabled(false)
            }
        }
    #endif

    var body: some Scene {
        // One window, because the app has one book, open at one page. On iPad that is a
        // line of Config/iOS-Info.plist.
        #if os(macOS)
            Window(Text(.windowBook), id: Self.windowIdentifier) {
                BookRoot(opener: opener)
                    .themed(by: themeSetting)
                    .onAppear {
                        saveGuard.showWindow = { openWindow(id: Self.windowIdentifier) }
                    }
            }
            // Just wide enough for a whole page.
            .defaultSize(width: Theme.notebook.spacing.pageWidth, height: 860)
            .commands { ImportFromDevicesCommands() }
            Settings { SettingsWindow(opener: opener).themed(by: themeSetting) }
                // Left to itself, the window has the least height of its content for good.
                .defaultSize(width: 560, height: 640)
        #else
            WindowGroup {
                BookRoot(opener: opener).themed(by: themeSetting)
            }
        #endif
    }
}
