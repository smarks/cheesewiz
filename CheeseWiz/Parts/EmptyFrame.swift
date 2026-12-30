import CheeseWizCore
import SwiftUI

/// A dashed frame standing where a picture or the map goes.
struct EmptyFrame<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.shapes.cornerRadius)
        content
            .multilineTextAlignment(.center)
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.rule.opacity(0.25), in: shape)
            .overlay {
                shape.strokeBorder(
                    theme.colors.rule,
                    style: StrokeStyle(lineWidth: 1, dash: theme.shapes.dash)
                )
            }
    }
}
