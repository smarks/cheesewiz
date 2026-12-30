import CheeseWizCore
import SwiftUI

/// Keeps the cursor in sight while a field on a page grows with its text. SwiftUI scrolls
/// when a field takes the cursor and not again, so that later lines would be typed behind
/// the keyboard, or below the foot of a Mac's window. `pageColumn()` has this, and so has
/// every field in it.
struct CursorInSight: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let changes = NotificationCenter.default.publisher(for: FieldEditor.textChange)
        content.onReceive(changes) { change in
            guard let editor = change.object as? FieldEditor else { return }
            // Afterwards, when the page knows the new text.
            Task { editor.scrollPageToCursor(margin: theme.spacing.sectionGap) }
        }
    }
}

#if os(iOS)
    private typealias FieldEditor = UITextView

    extension UITextView {
        fileprivate static var textChange: Notification.Name { textDidChangeNotification }

        /// Scrolls the page around this field as little as shows the cursor's line, with the
        /// margin above and below it that the page has room for.
        fileprivate func scrollPageToCursor(margin: CGFloat) {
            guard let cursor = selectedTextRange?.end, let page else { return }
            window?.layoutIfNeeded()
            var line = caretRect(for: cursor)
            // A field that is as tall as it gets may still be scrolling to the cursor.
            line.origin.y = max(min(line.minY, bounds.maxY - line.height), bounds.minY)
            let wanted = convert(line, to: page).insetBy(dx: 0, dy: -margin)
            // A scroll view goes past its own edge to show what is asked for there.
            let onPage = wanted.intersection(CGRect(origin: .zero, size: page.contentSize))
            page.scrollRectToVisible(onPage, animated: false)
        }

        /// The first view that scrolls of those this field is in.
        private var page: UIScrollView? {
            var ancestor = superview
            while let view = ancestor {
                if let page = view as? UIScrollView { return page }
                ancestor = view.superview
            }
            return nil
        }
    }
#else
    private typealias FieldEditor = NSTextView

    extension NSTextView {
        fileprivate static var textChange: Notification.Name { didChangeNotification }

        /// Scrolls the page around this field as little as shows the cursor's line, with the
        /// margin above and below it that the page has room for.
        fileprivate func scrollPageToCursor(margin: CGFloat) {
            // An editor of many lines has a scroll view of its own inside the page's.
            let own = enclosingScrollView.flatMap { $0.documentView === self ? $0 : nil }
            let field = own ?? self
            guard let page = field.enclosingScrollView?.documentView else { return }
            window?.layoutIfNeeded()
            guard var line = cursorLine else { return }
            // A field that is as tall as it gets may still be scrolling to the cursor.
            let shown = own?.documentVisibleRect ?? bounds
            line.origin.y = max(min(line.minY, shown.maxY - line.height), shown.minY)
            page.scrollToVisible(convert(line, to: page).insetBy(dx: 0, dy: -margin))
        }

        private var cursorLine: CGRect? {
            guard let layout = textLayoutManager,
                let cursor = layout.textSelections.last?.textRanges.last
            else { return nil }
            var line: CGRect?
            layout.enumerateTextSegments(in: cursor, type: .selection) { _, frame, _, _ in
                line = frame.offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
                return false
            }
            return line
        }
    }
#endif
