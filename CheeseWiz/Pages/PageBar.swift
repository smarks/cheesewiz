import CheeseWizCore
import SwiftUI

extension View {
    /// Puts a bar at the foot of a page that scrolls. The keyboard covers the bar, where an
    /// inset would lift it over the text being typed.
    func barAtFoot(@ViewBuilder bar: () -> some View) -> some View {
        modifier(BarAtFoot(bar: bar()))
    }
}

private struct BarAtFoot<Bar: View>: ViewModifier {
    let bar: Bar
    @State private var barHeight: CGFloat = 0
    /// From the top of the page to the keyboard, and to where the bar stands under it.
    @State private var heightToKeyboard: CGFloat = 0
    @State private var fullHeight: CGFloat = 0

    /// As much of the bar as shows. With large text and the phone on its side, room kept
    /// for a bar that is behind the keyboard would leave none for the text being typed.
    private var barHeightInSight: CGFloat {
        max(0, barHeight - (fullHeight - heightToKeyboard))
    }

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.bottom, barHeightInSight)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { heightToKeyboard = $0 }
            .overlay {
                bar
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { barHeight = $0 }
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { fullHeight = $0 }
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
    }
}

/// The bar at the foot of an iPhone page: the arrows, and the page's number between them.
struct PageBar: View {
    let book: OpenBook
    let cheese: Cheese
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            PageRule()
            HStack {
                PageTurnButton(book: book, direction: .previous)
                PagePosition(book: book, cheese: cheese)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                PageTurnButton(book: book, direction: .next)
            }
            .buttonStyle(PillButtonStyle())
            .padding(.horizontal, theme.spacing.pageMargin.width)
            .padding(.vertical, 4)
        }
        .background(theme.colors.paper)
    }
}
