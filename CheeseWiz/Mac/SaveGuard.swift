#if os(macOS)
    import AppKit

    /// Saves what was typed when the reader goes to another app, of which the Mac's scene
    /// phase says nothing, and stops a quit that would lose it.
    @MainActor
    final class SaveGuard: NSObject, NSApplicationDelegate {
        typealias Ask = @MainActor (Trouble) -> UnsavedChangeAlert.Answer

        private let opener: BookOpener
        private let ask: Ask
        /// Opens the app's window, or brings it to the front. SwiftUI gives the way to do
        /// that to its views only, so the window hands it over.
        var showWindow: @MainActor () -> Void = {}

        override convenience init() {
            self.init(opener: .atLaunch, ask: UnsavedChangeAlert.ask)
        }

        init(opener: BookOpener, ask: @escaping Ask) {
            self.opener = opener
            self.ask = ask
        }

        func applicationDidResignActive(_ notification: Notification) {
            // A failure is on the page when the reader comes back.
            _ = troubleSaving()
        }

        /// The app is its one window, so closing that quits, and saves as any quit does.
        func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
            true
        }

        func applicationShouldTerminate(
            _ sender: NSApplication
        ) -> NSApplication.TerminateReply {
            while let trouble = troubleSaving() {
                switch ask(trouble) {
                case .tryAgain: continue
                case .goBack:
                    // The window may be closed. Without it the Mac takes the question for
                    // the last window, and quits, and so asks, each time that closes.
                    showWindow()
                    return .terminateCancel
                case .leaveUnsaved: return .terminateNow
                }
            }
            return .terminateNow
        }

        /// Saves, and gives what went wrong if that failed.
        private func troubleSaving() -> Trouble? {
            guard case .open(let book) = opener.state else { return nil }
            book.saveEdits()
            return book.troubles.first { $0.kind == .saving }
        }
    }
#endif
