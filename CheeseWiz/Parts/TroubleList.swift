import SwiftUI

/// What has gone wrong, above the page. It scrolls by itself and takes no more than half
/// the height, so that in large text the page and every button can still be reached.
struct TroubleList: View {
    let book: OpenBook
    @State private var height: CGFloat = 0

    var body: some View {
        if !book.troubles.isEmpty {
            // In a stack with the page, which also takes any height, this is offered half.
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(book.troubles) { trouble in
                        TroubleRow(trouble: trouble) { book.dealWith(trouble) }
                    }
                }
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: height)
        }
    }
}
