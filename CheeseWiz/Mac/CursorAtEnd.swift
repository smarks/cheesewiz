#if os(macOS)
    import SwiftUI

    /// Puts the cursor of a text that opens behind its last letter, as iOS does. The Mac
    /// selects all of a name, and the first key pressed would replace it.
    ///
    /// It goes by the window and not by `FocusState`, which can say that a field has the
    /// cursor before or after it is so.
    struct CursorAtEnd: NSViewRepresentable {
        func makeNSView(context: Context) -> NSView { BehindEditor() }

        func updateNSView(_ view: NSView, context: Context) {}
    }

    /// Lies behind the editor of the text, and is as large.
    private final class BehindEditor: NSView {
        private var observation: NSKeyValueObservation?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observation = window?.observe(\.firstResponder, options: .initial) { [weak self] _, _ in
                // The Mac selects the text after it has given it the cursor.
                Task { @MainActor in self?.moveCursor() }
            }
        }

        /// Once, and never in a text that the reader has begun to change.
        private func moveCursor() {
            guard observation != nil, let editor = window?.firstResponder as? NSTextView,
                editor.convert(editor.visibleRect, to: nil).intersects(convert(bounds, to: nil))
            else { return }
            let all = NSRange(location: 0, length: (editor.string as NSString).length)
            guard all.length > 0, editor.selectedRange() == all else { return }
            editor.moveToEndOfDocument(nil)
            observation = nil
        }
    }
#endif
