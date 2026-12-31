import CheeseWizCore
import SwiftUI

/// Five stars to press. The star that is the rating takes it away when pressed again.
/// VoiceOver has the five as one control, turned up and down.
struct RatingControl: View {
    @Binding var rating: StarRating?
    /// Says what is rated, where the control is one of several.
    var label: LocalizedStringResource = .ratingLabel
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(StarRating.allCases, id: \.self) { star in
                Button {
                    rating = star == rating ? nil : star
                } label: {
                    StarRow.star(at: star.rawValue, of: Double(rating?.rawValue ?? 0)).touchTarget()
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.colors.accent)
        .accessibilityElement(children: .ignore)
        // On the Mac an element with no role has no value.
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(rating.map { .ratingValue($0.rawValue) } ?? .ratingNone))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: rating = rating.oneHigher
            case .decrement: rating = rating.oneLower
            @unknown default: break
            }
        }
        // A double tap in VoiceOver that nothing answers is a tap on the middle of the
        // element, which is the third star.
        .accessibilityAction {}
        // That action alone would have it read as a button.
        .accessibilityRemoveTraits(.isButton)
        .accessibilityIdentifier("rating")
    }
}

extension StarRating? {
    /// The steps of the control: not rated, and then one star to five.
    var oneHigher: StarRating? { StarRating(rawValue: (self?.rawValue ?? 0) + 1) ?? .five }
    var oneLower: StarRating? { StarRating(rawValue: (self?.rawValue ?? 0) - 1) }
}
