import CheeseWizCore
import SwiftUI

/// A rating as five stars, to the half star. What it is beside says it for VoiceOver.
struct StarRow: View {
    private let stars: Double

    init(rating: AverageRating) { stars = rating.stars }

    init(rating: StarRating) { stars = Double(rating.rawValue) }

    var body: some View {
        HStack(spacing: 1) {
            ForEach(1...5, id: \.self) { Self.star(at: $0, of: stars) }
        }
    }

    /// One of the five, counted from 1.
    static func star(at position: Int, of stars: Double) -> Image {
        Image(systemName: symbolName(at: Double(position), of: stars))
    }

    private static func symbolName(at position: Double, of stars: Double) -> String {
        if stars >= position { return "star.fill" }  // not displayed
        if stars >= position - 0.5 { return "star.leadinghalf.filled" }  // not displayed
        return "star"  // not displayed
    }
}

extension StarRow {
    /// As a list shows them: small, in the color that stands out.
    func inAList() -> some View { modifier(StarsInAList()) }
}

private struct StarsInAList: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.font(theme.fonts.caption).foregroundStyle(theme.colors.accent)
    }
}
