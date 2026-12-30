import CheeseWizCore
import SwiftUI

/// The attributes and the tags, each a label and its values.
struct AttributeList: View {
    let rows: [CheeseValues.OfKind]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(rows) { row in
                RowOrStack(spacing: 4) {
                    Text(row.kind.label).quietText().accessibilityHidden(true)
                    ValueChips(
                        kind: row.kind,
                        names: row.names,
                        alignment: typeSize.isAccessibilitySize ? .leading : .trailing
                    )
                }
            }
        }
    }
}
