import CheeseWizCore
import Foundation
import Observation
import SwiftUI

/// The theme the reader chose, one for every window, kept from launch to launch.
@MainActor
@Observable
final class ThemeSetting {
    /// The one the app uses.
    static let atLaunch: ThemeSetting = {
        #if DEBUG
            if FixtureBook.isAskedFor, let defaults = UserDefaults(suiteName: FixtureBook.suite) {
                // First, because opening a fixture book empties them.
                _ = BookOpener.atLaunch
                return ThemeSetting(defaults: defaults)
            }
        #endif
        return ThemeSetting(defaults: .standard)
    }()

    private(set) var theme: Theme
    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "theme"  // not displayed

    /// A theme this version does not have, which a later one may have stored, leaves the
    /// default.
    init(defaults: UserDefaults) {
        self.defaults = defaults
        let stored = defaults.string(forKey: Self.key)
        theme = Theme.all.first { $0.id == stored } ?? .notebook
    }

    func choose(_ theme: Theme) {
        self.theme = theme
        defaults.set(theme.id, forKey: Self.key)
    }
}

extension View {
    /// Shows a window in the theme the reader chose, and lets Settings in it change that.
    func themed(by setting: ThemeSetting) -> some View { modifier(ChosenTheme(setting: setting)) }
}

private struct ChosenTheme: ViewModifier {
    let setting: ThemeSetting

    func body(content: Content) -> some View {
        content.environment(\.theme, setting.theme).environment(setting)
    }
}
