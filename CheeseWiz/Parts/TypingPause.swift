import SwiftUI

extension View {
    /// Saves what is typed in this field whenever the typing pauses, so that a crash or an
    /// empty battery takes the last few words and not all of a long note. The record has
    /// each letter already, and the field and its cursor are left alone. The book is not
    /// read again until the field is left or a photo comes, so a page whose name is being
    /// typed keeps its place in the order.
    func savesAtPauses(in text: String, of book: OpenBook) -> some View {
        modifier(SavesAtPauses(text: text, book: book))
    }
}

private struct SavesAtPauses: ViewModifier {
    let text: String
    let book: OpenBook
    @Environment(\.typingPause) private var pause

    func body(content: Content) -> some View {
        // Each letter ends the wait that the one before it began, and begins another.
        content.task(id: text) {
            guard book.hasUnsavedEdits else { return }
            await pause.wait()
            if !Task.isCancelled { book.saveAtPause() }
        }
    }
}

/// How long typing has to stop to count as a pause. A test puts one of its own in the
/// environment, and ends the pause itself.
struct TypingPause: Sendable {
    /// Returns when the pause is over, or as soon as the task is cancelled.
    var wait: @MainActor @Sendable () async -> Void = {
        do {
            try await Task.sleep(for: length)
        } catch {
            // Cancelled, which is all that ends a sleep early. The caller asks about it.
        }
    }

    private static let length: Duration = {
        #if DEBUG
            // For the UI tests of what else saves, which a pause would hide.
            if ProcessInfo.processInfo.arguments.contains("-endlessTypingPause") {  // not displayed
                return .seconds(86_400)
            }
        #endif
        return .seconds(1)
    }()
}

extension EnvironmentValues {
    @Entry var typingPause = TypingPause()
}
