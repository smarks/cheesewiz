import CheeseWizCore
import SwiftUI

/// The rows a field offers under itself, worked from the keyboard while the cursor stays in
/// the field: the arrows reach a row and Return chooses it.
extension View {
    /// Takes the up arrow as -1 and the down arrow as 1. The field keeps an arrow that
    /// `move` has no use for, and those of an input method, which picks a word with them.
    func onArrowKeys(_ move: @escaping (Int) -> Bool) -> some View {
        onKeyPress(keys: [.upArrow, .downArrow]) { press in
            guard !InputMethod.isComposing else { return .ignored }
            return move(press.key == .upArrow ? -1 : 1) ? .handled : .ignored
        }
    }

    #if os(iOS)
        /// Takes Return on a keyboard with keys, which would take the cursor out of the field:
        /// out of one of several lines as the key is let go. The field keeps one that is not
        /// wanted, and those of an input method.
        func onReturnKey(
            if isWanted: @escaping () -> Bool = { true },
            perform act: @escaping () -> Void
        ) -> some View {
            onKeyPress(keys: [.return], phases: .all) { press in
                guard !InputMethod.isComposing, isWanted() else { return .ignored }
                if press.phase == .down { act() }
                return .handled
            }
        }
    #endif

    /// Marks the row that Return chooses.
    func chosenByReturn(_ isChosen: Bool) -> some View {
        modifier(ChosenByReturn(isChosen: isChosen))
    }
}

private struct ChosenByReturn: ViewModifier {
    let isChosen: Bool
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .background {
                if isChosen {
                    RoundedRectangle(cornerRadius: theme.shapes.cornerRadius)
                        .fill(theme.colors.chipFill)
                }
            }
            .accessibilityValue(Text(.pickerReturnChooses), isEnabled: isChosen)
    }
}

/// The part of the system that makes one letter or word of several keys, as for Japanese
/// and Chinese.
@MainActor
enum InputMethod {
    /// Whether the field with the cursor holds letters that are not a word yet.
    static var isComposing: Bool {
        #if os(macOS)
            NSApp.windows.contains {
                ($0.firstResponder as? NSTextView)?.hasMarkedText() == true
            }
        #else
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .contains(where: \.holdsMarkedText)
        #endif
    }
}

#if os(iOS)
    extension UIView {
        fileprivate var holdsMarkedText: Bool {
            isFirstResponder && (self as? any UITextInput)?.markedTextRange != nil
                || subviews.contains(where: \.holdsMarkedText)
        }
    }
#endif
