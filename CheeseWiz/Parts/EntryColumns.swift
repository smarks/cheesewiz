import SwiftUI

/// The columns of a page that has room for more than one.
enum Columns {
    static let gap: CGFloat = 28

    /// How many fit in a width. The text sizes for accessibility need all of it for one.
    static func count(
        in width: CGFloat, ofAtLeast least: CGFloat, at typeSize: DynamicTypeSize
    ) -> Int {
        typeSize.isAccessibilitySize ? 1 : max(Int((width + gap) / (least + gap)), 1)
    }
}

/// Entries in columns, one column filled after the other, so that the first are at the top of
/// the first. Each entry is made when it is scrolled to.
struct EntryColumns<Item, ID: Hashable, Entry: View>: View {
    let items: [Item]
    let id: KeyPath<Item, ID>
    let count: Int
    @ViewBuilder let entry: (Item) -> Entry

    var body: some View {
        let length = (items.count + count - 1) / count
        HStack(alignment: .top, spacing: Columns.gap) {
            ForEach(0..<count, id: \.self) { column in
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(items.dropFirst(column * length).prefix(length), id: id, content: entry)
                }
                // Read whole, one after the other.
                .accessibilityElement(children: .contain)
            }
        }
    }
}
