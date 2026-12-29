import Foundation
import Testing

#if canImport(UIKit)
    import UIKit
#endif

/// Runs inside the app, so `Bundle.main` is the app's own bundle. An app without an icon
/// still builds and runs, so nothing else notices.
struct AppIconTests {
    #if canImport(UIKit)
        @Test func theBuiltAppHasItsIcon() throws {
            let icons = try #require(
                Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
            )
            let primaryIcon = try #require(icons["CFBundlePrimaryIcon"] as? [String: Any])
            #expect(primaryIcon["CFBundleIconName"] as? String == "AppIcon")
            let files = try #require(primaryIcon["CFBundleIconFiles"] as? [String])
            #expect(files.contains { UIImage(named: $0) != nil })
        }
    #else
        @Test func theBuiltAppHasItsIcon() throws {
            let name = try #require(
                Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") as? String
            )
            #expect(name == "AppIcon")
            #expect(Bundle.main.url(forResource: name, withExtension: "icns") != nil)
        }
    #endif
}
