#if os(iOS)
    import SwiftUI
    import Testing
    import UIKit

    @testable import CheeseWiz

    /// Opens a field in a window of an iPhone or iPad, where a test has no finger to press the
    /// field's pencil: it is told to open as the name of a new cheese is, and is given the
    /// cursor.
    @MainActor
    @Observable
    final class Pencil {
        fileprivate var field: AnyHashable?

        @discardableResult
        func open(_ field: some Hashable, in window: UIWindow) async throws -> UITextView {
            let before = window.all(UITextView.self)
            func opened() -> UITextView? {
                window.all(UITextView.self).first { !before.contains($0) }
            }
            self.field = AnyHashable(field)
            var editor: UITextView?
            try await wait {
                editor = opened()
                return editor?.becomeFirstResponder() == true
            }
            return editor!
        }
    }

    struct WithPencil<Root: View>: View {
        let pencil: Pencil
        let root: Root

        var body: some View { root.environment(\.fieldAwaitingCursor, pencil.field) }
    }
#endif
