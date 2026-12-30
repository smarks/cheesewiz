import CheeseWizCore
import SwiftUI

/// A row of choices as pills, of which one is chosen.
struct ChoicePills<Choice: Hashable>: View {
    let title: LocalizedStringResource
    /// Where the choices do not say by themselves what they are about.
    var showsTitle = false
    let choices: [Choice]
    let chosen: Choice?
    let name: (Choice) -> LocalizedStringResource
    /// Whoever turns a choice off says why beside the pills.
    var isOffered: (Choice) -> Bool = { _ in true }
    let choose: (Choice) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        FlowLayout {
            if showsTitle { Text(title).quietText().accessibilityHidden(true) }
            ForEach(choices, id: \.self) { choice in
                Button(name(choice)) { choose(choice) }
                    .buttonStyle(PillButtonStyle(isChosen: choice == chosen))
                    .disabled(!isOffered(choice))
                    .accessibilityAddTraits(choice == chosen ? .isSelected : [])
            }
        }
        .font(theme.fonts.caption)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(title))
    }
}
