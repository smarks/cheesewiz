import SwiftUI

/// A button that says what is chosen, and opens the choices as a menu.
struct ChoiceMenu<Choice: Hashable>: View {
    let choices: [Choice]
    @Binding var chosen: Choice
    let name: (Choice) -> LocalizedStringResource
    /// What is chosen, with the words that say what it is about.
    let title: LocalizedStringResource
    /// Whether the button has all of the title on it, or only what is chosen.
    var showsWholeTitle = true

    var body: some View {
        Menu {
            Picker(selection: $chosen) {
                ForEach(choices, id: \.self) { Text(name($0)) }
            } label: {
                EmptyView()
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 4) {
                Text(showsWholeTitle ? title : name(chosen))
                Image(systemName: "chevron.down").imageScale(.small).accessibilityHidden(true)
            }
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(PillButtonStyle())
        .accessibilityLabel(Text(title))
    }
}
