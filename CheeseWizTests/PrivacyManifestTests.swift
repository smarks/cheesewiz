import Foundation
import Testing

/// The App Store refuses an upload that uses one of the APIs on Apple's list of
/// "required reason API" and does not say why in this file.
struct PrivacyManifestTests {
    @Test func theAppDeclaresUserDefaultsAndNoTrackingOrCollectedData() throws {
        // These tests run inside the app, so this is the file as it ships.
        let file = try #require(
            Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy")
        )
        let manifest = try PropertyListDecoder().decode(Manifest.self, from: Data(contentsOf: file))
        #expect(!manifest.NSPrivacyTracking)
        #expect(manifest.NSPrivacyTrackingDomains.isEmpty)
        #expect(manifest.NSPrivacyCollectedDataTypes.isEmpty)
        // CA92.1: information that only the app itself can read.
        #expect(
            manifest.NSPrivacyAccessedAPITypes == [
                Manifest.AccessedAPI(
                    NSPrivacyAccessedAPIType: "NSPrivacyAccessedAPICategoryUserDefaults",
                    NSPrivacyAccessedAPITypeReasons: ["CA92.1"]
                )
            ]
        )
    }

    /// Named as the file's keys are.
    private struct Manifest: Decodable {
        let NSPrivacyTracking: Bool
        let NSPrivacyTrackingDomains: [String]
        let NSPrivacyCollectedDataTypes: [[String: String]]
        let NSPrivacyAccessedAPITypes: [AccessedAPI]

        struct AccessedAPI: Decodable, Equatable {
            let NSPrivacyAccessedAPIType: String
            let NSPrivacyAccessedAPITypeReasons: [String]
        }
    }
}
