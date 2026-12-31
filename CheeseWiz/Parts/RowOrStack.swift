import SwiftUI

/// Its views side by side, or one above the other at the text sizes for accessibility,
/// which need the whole width for each.
struct RowOrStack<Content: View>: View {
    let spacing: CGFloat
    var stacksFrom = DynamicTypeSize.accessibility1
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout =
            typeSize >= stacksFrom
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: spacing))
        layout { content }
    }
}
