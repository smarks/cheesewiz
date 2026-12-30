import SwiftUI

/// The average rating and the numbers of tastings and makes, beside the name. The numbers
/// go below the stars, whole, where there is no room beside them.
struct SummaryLine: View {
    let summary: LogSummary

    var body: some View {
        FlowLayout(spacing: 5) {
            if summary.isEmpty {
                Text(.summaryEmpty)
            } else {
                if let rating = summary.averageRating { StarRow(rating: rating) }
                Text(.summaryCounts(summary.tastingCount, summary.batchCount))
            }
        }
        .quietText()
        .accessibilityElement(children: .ignore)
        // On the Mac an element with no role has no value.
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(Text(spoken))
        .accessibilityIdentifier("summary")
    }

    /// The wireframe's two bare numbers, with what they count.
    private var spoken: String {
        if summary.isEmpty { return String(localized: .summaryEmpty) }
        var parts = [
            String(localized: .summaryTastings(summary.tastingCount)),
            String(localized: .summaryMakes(summary.batchCount)),
        ]
        if let rating = summary.averageRating {
            parts.insert(String(localized: .summaryRating(rating.stars.formatted())), at: 0)
        }
        return parts.formatted(.list(type: .and, width: .narrow))
    }
}
