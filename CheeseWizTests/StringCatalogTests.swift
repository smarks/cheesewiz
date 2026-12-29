import CheeseWizCore
import Foundation
import Testing

/// Runs inside the app, so `Bundle.main` is the app's own bundle.
struct StringCatalogTests {
    /// `CheeseWizCore` names these keys itself, so the compiler cannot check them.
    @Test func everyThemeNameIsInTheStringCatalog() {
        for theme in Theme.all {
            let name = Bundle.main.localizedString(
                forKey: theme.name.key,
                value: "missing",
                table: nil
            )
            #expect(name != "missing", "\(theme.name.key) is not in the catalog")
        }
    }
}
