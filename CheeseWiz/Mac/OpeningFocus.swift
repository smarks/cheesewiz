#if os(macOS)
    import SwiftUI

    /// Takes the keys when a window opens. The Mac would give them to the first field, with
    /// the cheese's name in it selected, and the first key pressed would replace the name.
    struct OpeningFocus: NSViewRepresentable {
        func makeNSView(context: Context) -> NSView { KeyTaker() }

        func updateNSView(_ view: NSView, context: Context) {}

        private final class KeyTaker: NSView {
            override var acceptsFirstResponder: Bool { true }

            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                window?.initialFirstResponder = self
            }
        }
    }
#endif
