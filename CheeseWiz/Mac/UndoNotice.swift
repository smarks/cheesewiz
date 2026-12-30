#if os(macOS)
    import AppKit

    /// Has the book keep what Undo and Redo do to a text. An `NSTextView` on TextKit 2, as
    /// SwiftUI's are, gives notice when something is typed in it and not when that is undone,
    /// so SwiftUI would show one text and leave another in the book. This gives the notice, for
    /// every field of the app, and not only for the one with the cursor: Undo can go on to what
    /// was typed before that, in another field.
    ///
    /// It is no view modifier, because SwiftUI does not take the notice from one: within an
    /// update of its own it puts the text back that the book had.
    @MainActor
    final class UndoNotice: NSObject {
        /// The fields that were typed in, each with the text it last gave notice of.
        private let noticed = NSMapTable<NSTextView, NSString>.weakToStrongObjects()

        override init() {
            super.init()
            observe(NSText.didChangeNotification, #selector(textDidChange))
            observe(.NSUndoManagerDidUndoChange, #selector(didUndoOrRedo))
            observe(.NSUndoManagerDidRedoChange, #selector(didUndoOrRedo))
        }

        private func observe(_ name: Notification.Name, _ selector: Selector) {
            NotificationCenter.default.addObserver(
                self, selector: selector, name: name, object: nil)
        }

        @objc private func textDidChange(_ change: Notification) {
            guard let field = change.object as? NSTextView else { return }
            // A copy: a text view gives out its own string, which goes on changing.
            noticed.setObject(NSString(string: field.string), forKey: field)
        }

        @objc private func didUndoOrRedo(_ notification: Notification) {
            let fields = noticed.keyEnumerator().allObjects.compactMap { $0 as? NSTextView }
            for field in fields where noticed.object(forKey: field) != field.string as NSString {
                field.didChangeText()
            }
        }
    }
#endif
