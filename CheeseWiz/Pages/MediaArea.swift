import CheeseWizCore
import SwiftUI

/// The thumbnails, the default picture and the map. Phases 3 and 4 of docs/plan.md bring
/// the pictures and the map; until then dashed frames hold their places.
struct MediaArea: View {
    let regions: [String]

    var body: some View {
        VStack(spacing: 8) {
            picture.aspectRatio(2.6, contentMode: .fit)
            HStack(spacing: 6) {
                // Three of the wireframe's six places; the controls for photos take the rest.
                HStack(spacing: 6) { thumbnails }.frame(maxWidth: .infinity)
                Text(.pagePhotosNone).quietText().frame(maxWidth: .infinity)
            }
            map.frame(minHeight: 90)
        }
    }

    private var thumbnails: some View {
        ForEach(0..<3, id: \.self) { _ in
            EmptyFrame { Spacer() }.frame(height: 48)
        }
        .accessibilityHidden(true)
    }

    private var picture: some View {
        EmptyFrame { Text(.pagePictureNone).quietText() }
            .accessibilityIdentifier("picture-area")
    }

    private var map: some View {
        EmptyFrame {
            if regions.isEmpty {
                Text(.pageMapNone).quietText()
            } else {
                Label {
                    Text(regions.formatted(.list(type: .and)))
                } icon: {
                    Image(systemName: "mappin.circle.fill")
                }
                .quietText()
            }
        }
        .accessibilityIdentifier("map-area")
    }
}
