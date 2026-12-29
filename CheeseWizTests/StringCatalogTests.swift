import CheeseWizCore
import Foundation
import Testing

/// Runs inside the app, so `Bundle.main` is the app's own bundle.
///
/// `CheeseWizCore` names these keys itself, so the compiler cannot check them.
struct StringCatalogTests {
    @Test func everyThemeNameIsInTheStringCatalog() {
        for theme in Theme.all {
            expectInCatalog(theme.name)
        }
    }

    /// Reading the kinds here also shows that the app carries the file they come from.
    @Test func everyAttributeKindLabelIsInTheStringCatalog() throws {
        let kinds = try AttributeKinds.bundled().all
        #expect(!kinds.isEmpty)
        for kind in kinds {
            expectInCatalog(kind.label)
        }
    }

    private func expectInCatalog(_ text: LocalizedStringResource) {
        let found = Bundle.main.localizedString(forKey: text.key, value: "missing", table: nil)
        #expect(found != "missing", "\(text.key) is not in the catalog")
    }
}
