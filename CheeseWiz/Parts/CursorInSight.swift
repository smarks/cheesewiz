import CheeseWizCore
import SwiftUI

/// Keeps the cursor in sight while a field on a page grows with its text. SwiftUI scrolls
/// when a field takes the cursor and not again, so that later lines would be typed behind
/// the keyboard, or below the foot of a Mac's window. `pageColumn()` has this, and so has
/// every field in it.
struct CursorInSight: ViewModifier {
    @Environment(\.keepsCursorInSight) private var isWanted
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let changes = NotificationCenter.default.publisher(for: FieldEditor.textChange)
        content.onReceive(changes) { change in
            guard isWanted, let editor = change.object as? FieldEditor else { return }
            // Afterwards, when the page knows the new text.
            Task { editor.scrollPageToCursor(margin: theme.spacing.sectionGap) }
        }
        #if os(iOS)
            .onReceive(
                NotificationCenter.default.publisher(for: UITextView.textDidBeginEditingNotification)
            ) { change in
                FieldWithCursor.shared.editor = change.object as? UITextView
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { _ in
                if isWanted { FieldWithCursor.shared.holdStill() }
            }
        #endif
    }
}

extension EnvironmentValues {
    /// False while the page keeps the field with the cursor in sight in a way of its own.
    @Entry var keepsCursorInSight = true
}

#if os(iOS)
    /// Keeps the line being typed where it is on the screen when something above it on the page
    /// comes or goes, such as a photo and the row that says it is being added. The page would
    /// otherwise push the line down, behind the keyboard if there is a lot.
    @MainActor
    private final class FieldWithCursor {
        /// One for all pages, since one field at a time has the cursor.
        static let shared = FieldWithCursor()

        weak var editor: UITextView? {
            didSet { topOnPage = editor?.topOnPage }
        }
        private var topOnPage: CGFloat?

        func holdStill() {
            guard let editor, editor.isFirstResponder, let page = editor.page else { return }
            let (before, offset) = (topOnPage, page.contentOffset.y)
            editor.window?.layoutIfNeeded()
            topOnPage = editor.topOnPage
            guard let before, let topOnPage, topOnPage != before else { return }
            // From the offset before the layout: a page that gets shorter is scrolled back to
            // its end by the layout itself, and that is not to be added to the field's way.
            page.contentOffset.y = max(
                offset + topOnPage - before, -page.adjustedContentInset.top
            )
        }
    }
#endif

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

        /// How far down its page the field is, however far that is scrolled.
        fileprivate var topOnPage: CGFloat? {
            page.map { convert(bounds, to: $0).minY }
        }

        /// The first view that scrolls of those this field is in.
        fileprivate var page: UIScrollView? {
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
