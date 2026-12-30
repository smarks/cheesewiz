#if os(macOS)
    import AppKit

    /// Says that photos are still on their way into the book, or were refused and exist nowhere
    /// else, and asks whether to quit without them.
    @MainActor
    enum PhotosAtRiskAlert {
        static func leavesPhotos(_ count: Int) -> Bool {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = String(localized: .photosQuitTitle(count))
            alert.informativeText = String(localized: .photosQuitMessage)
            alert.addButton(withTitle: String(localized: .cancel))
            alert.addButton(withTitle: String(localized: .photosQuitAnyway))
                .hasDestructiveAction = true
            return alert.runModal() == .alertSecondButtonReturn
        }
    }
#endif
