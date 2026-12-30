import XCTest

/// What the tests of photos share.
extension BookTestCase {
    /// Photo files stand in for those the reader would choose in the system's panel.
    @MainActor
    func launchWithPhotoFiles(
        _ fixture: Fixture, inLargestText: Bool = false, savesAtPauses: Bool = true,
        animates: Bool = false
    ) {
        app.launchEnvironment["FIXTURE_PHOTOS"] = "1"
        launch(
            fixture, inLargestText: inLargestText, savesAtPauses: savesAtPauses,
            animates: animates
        )
    }

    @MainActor
    func chooseFiles() {
        choose("Choose files…", in: element("add-photos"))
    }

    #if os(iOS)
        @MainActor
        func turn(to orientation: UIDeviceOrientation) {
            XCUIDevice.shared.orientation = orientation
            wait(until: "the device has turned") {
                let screen = app.windows.firstMatch.frame
                return (screen.width > screen.height) == orientation.isLandscape
            }
            let parts = [button("previous-page"), element("page-picture")]
            var last: [CGRect] = []
            var sameLooks = 0
            wait(until: "the page stands still") {
                let frames = parts.map(\.frame)
                sameLooks = frames == last ? sameLooks + 1 : 0
                last = frames
                return sameLooks == 3
            }
        }
    #endif
}
