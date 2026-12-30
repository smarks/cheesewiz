import SwiftUI

/// Scrolls by itself, and is no higher than what is in it. In a stack with something that
/// takes any height it gets half at most, so that in large text both can be reached.
struct FittedScroll<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            content.onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: height)
    }
}
