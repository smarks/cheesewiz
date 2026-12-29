import SwiftUI

@main
struct CheeseWizApp: App {
    var body: some Scene {
        WindowGroup {
            PlaceholderPage()
        }
        #if os(macOS)
            .defaultSize(width: 900, height: 640)
        #endif
    }
}
