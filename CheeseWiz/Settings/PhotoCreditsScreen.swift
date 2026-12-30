import CheeseWizCore
import SwiftUI

/// Whose photos the starter photos are, as their licenses ask, and what else in the app is
/// owed a credit.
struct PhotoCreditsScreen: View {
    let book: OpenBook
    /// Read once, when the page opens.
    @State private var credits: Result<[PhotoCredit], any Error>?
    @Environment(\.theme) private var theme

    var body: some View {
        SettingsPage(title: Text(.settingsCredits)) {
            switch credits {
            case .success(let credits):
                // Not a lazy stack: there are about fifty.
                ForEach(credits) { CreditRow(credit: $0) }
            case .failure(let error): UnreadPart(error: error)
            case nil: EmptyView()
            }
            PageRule()
            WebLink(title: Text(.settingsCreditsRegions), address: WebAddress.openStreetMap)
                .accessibilityIdentifier("region-credit")
        }
        .onSettingsPaper(of: book)
        .onAppear { credits = Result { try PhotoCredit.bundled() } }
    }
}

private struct CreditRow: View {
    let credit: PhotoCredit
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            PageRule()
            RowOrStack(spacing: theme.spacing.sectionGap) {
                CreditPicture(credit: credit)
                    .alignmentGuide(.firstTextBaseline) { $0[.top] + 14 }
                VStack(alignment: .leading, spacing: 4) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(credit.cheese).font(theme.fonts.bodyStrong)
                        Text(credit.caption)
                        Text(.settingsCreditsAuthor(credit.author))
                        Text(credit.changes).quietText()
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("photo-credit")
                    FlowLayout(spacing: theme.spacing.sectionGap) {
                        WebLink(title: Text(credit.license), address: credit.licenseLink)
                        WebLink(title: Text(.settingsCreditsSource), address: credit.source)
                            .accessibilityLabel(Text(.settingsCreditsSourceOf(credit.cheese)))
                    }
                }
            }
        }
    }
}

private struct CreditPicture: View {
    let credit: PhotoCredit
    @State private var picture: Result<CGImage, any Error>?
    @Environment(\.displayScale) private var displayScale
    @Environment(\.theme) private var theme

    private let side: CGFloat = 72

    var body: some View {
        Rectangle()
            .fill(theme.colors.rule.opacity(0.25))
            .overlay {
                switch picture {
                case .success(let picture):
                    Image(decorative: picture, scale: 1).resizable().scaledToFill()
                case .failure: Text(.settingsCreditsNoPicture).quietText().minimumScaleFactor(0.5)
                case nil: EmptyView()
                }
            }
            .frame(width: side, height: side)
            .clipShape(.rect(cornerRadius: theme.shapes.cornerRadius))
            .task {
                // Of the shorter side, which fills the square, for all but the longest photos.
                picture = await CreditPictures.shared.picture(
                    of: credit, longestSide: Int(side * displayScale * 1.5)
                )
            }
    }
}

/// Decodes the pictures one at a time, on a thread of its own.
private actor CreditPictures {
    static let shared = CreditPictures()

    private let queue = DispatchSerialQueue(label: "credit-pictures")  // not displayed
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    func picture(of credit: PhotoCredit, longestSide: Int) -> Result<CGImage, any Error> {
        Result { try credit.picture(longestSide: longestSide) }
    }
}
