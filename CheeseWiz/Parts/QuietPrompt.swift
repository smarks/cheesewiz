import SwiftUI

extension View {
    /// Shows what an empty field is for. The system's own prompt is too pale to read on
    /// paper, and is cut off where this one goes on to another line.
    func quietPrompt(_ words: LocalizedStringResource, isEmpty: Bool) -> some View {
        ZStack(alignment: .leading) {
            if isEmpty { Text(words).quietInk().accessibilityHidden(true) }
            self.accessibilityLabel(Text(words))
        }
    }
}
