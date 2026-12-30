import CheeseWizCore
import SwiftUI

/// A rating as five stars, to the half star. What it is beside says it for VoiceOver.
struct StarRow: View {
    let rating: AverageRating

    var body: some View {
        HStack(spacing: 1) {
            ForEach(1...5, id: \.self) { position in
                Image(systemName: symbolName(at: Double(position)))
            }
        }
    }

    private func symbolName(at position: Double) -> String {
        if rating.stars >= position { return "star.fill" }  // not displayed
        if rating.stars >= position - 0.5 { return "star.leadinghalf.filled" }  // not displayed
        return "star"  // not displayed
    }
}
