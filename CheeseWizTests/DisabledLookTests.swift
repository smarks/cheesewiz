import CheeseWizCore
import SwiftUI
import Testing

@testable import CheeseWiz

/// A disabled control is drawn paler than the same one enabled.
@MainActor
struct DisabledLookTests {
    private let savoie = MappedRegion.made("Savoie, France", 45.8, 6.5, span: 167_000)

    @Test func showInMapsLooksDisabledWithNoRegionToShow() throws {
        let enabled = try darkest(in: ShowInMaps(regions: [savoie], didNotOpen: .constant(false)))
        let disabled = try darkest(in: ShowInMaps(regions: [], didNotOpen: .constant(false)))
        #expect(disabled > enabled + 40, "\(disabled) disabled, \(enabled) enabled")
    }

    @Test func aPillLooksDisabled() throws {
        let pill = Button(.mapShowInMaps) {}.buttonStyle(PillButtonStyle())
        let (enabled, disabled) = (try darkest(in: pill), try darkest(in: pill.disabled(true)))
        #expect(disabled > enabled + 40, "\(disabled) disabled, \(enabled) enabled")
    }

    /// The darkest gray of a control as it is drawn on a page, from 0 to 255.
    private func darkest(in control: some View) throws -> Int {
        let theme = Theme.notebook
        let hosted = try HostedView(
            control
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.colors.paper)
                .foregroundStyle(theme.colors.ink)
                .environment(\.theme, theme)
                .environment(\.colorScheme, .light)
                .ignoresSafeArea(),
            size: CGSize(width: 300, height: 100)
        )
        defer { hosted.close() }
        let picture = try hosted.picture()
        var grays = [UInt8](repeating: 0, count: picture.width * picture.height)
        let context = CGContext(
            data: &grays, width: picture.width, height: picture.height, bitsPerComponent: 8,
            bytesPerRow: picture.width, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        )
        let bounds = CGRect(x: 0, y: 0, width: picture.width, height: picture.height)
        try #require(context).draw(picture, in: bounds)
        return Int(try #require(grays.min()))
    }
}
