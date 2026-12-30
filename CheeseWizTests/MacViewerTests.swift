#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// The viewer as the app opens it on the Mac, a sheet of the window, worked with the keys.
    @MainActor
    @Suite(.serialized)
    struct MacViewerTests {
        private let test: TestOpenBook
        private let brie: Cheese
        private let photos: [Photo]

        init() throws {
            test = try TestOpenBook(cheeses: "Brie")
            brie = try #require(test.book.lastPage)
            photos = try test.addPhotos(
                "Rind", "Wedge", "Board", to: .cheese(brie), picture: .made(width: 1_200, height: 900)
            )
        }

        /// The window, and the sheet with the viewer at this photo. Nothing in it was touched.
        private func opened(at index: Int) async throws -> (HostedView, NSWindow) {
            let viewing = PhotoViewing(photos[index], among: photos)
            let hosted = try HostedView(
                ViewerPage(book: test.book, cheese: brie, opened: viewing),
                size: CGSize(width: 700, height: 600)
            )
            try await hosted.wait(until: "the viewer is open") { hosted.hasSheet }
            let sheet = try #require(hosted.window.attachedSheet)
            try await wait(until: index + 1, in: sheet, of: hosted)
            return (hosted, sheet)
        }

        private func wait(until number: Int, in sheet: NSWindow, of hosted: HostedView) async throws {
            try await hosted.wait(until: "the viewer is at photo \(number)") {
                sheet.elements("viewer-position").first?.value == "\(number) of 3"
            }
        }

        private func captionField(of sheet: NSWindow) throws -> NSTextField {
            try #require(HostedView.views(NSTextField.self, in: sheet.contentView).first)
        }

        /// Puts the cursor in the caption, as a click there does.
        private func editor(in sheet: NSWindow, of hosted: HostedView) async throws -> NSText {
            let field = try captionField(of: sheet)
            sheet.makeFirstResponder(field)
            try await hosted.wait(until: "the caption has the cursor") {
                field.currentEditor() != nil
            }
            hosted.layOut()
            return try #require(field.currentEditor())
        }

        @Test func theKeysAreForThePhotosFromTheStart() async throws {
            let (hosted, sheet) = try await opened(at: 1)
            defer { hosted.close() }
            #expect(try captionField(of: sheet).currentEditor() == nil)
            for key in [PressedKey.letterX, .space, .enter, .delete] { try sheet.press(key) }
            for (arrow, number) in [
                (PressedKey.right, 3), (.right, 3), (.left, 2), (.left, 1), (.left, 1), (.right, 2),
            ] {
                try sheet.press(arrow)
                try await wait(until: number, in: sheet, of: hosted)
            }
            #expect(sheet.elements("viewer-picture").first?.label == "Wedge")
            #expect(photos.map(\.caption) == ["Rind", "Wedge", "Board"])
            #expect(!test.book.hasUnsavedEdits)
            try sheet.press(.escape)
            try await hosted.wait(until: "the viewer has closed") { !hosted.hasSheet }
        }

        @Test func inTheCaptionTheArrowKeysMoveTheCursor() async throws {
            let (hosted, sheet) = try await opened(at: 0)
            defer { hosted.close() }
            let editor = try await editor(in: sheet, of: hosted)
            // The cursor alone changes nothing.
            #expect(!test.book.hasUnsavedEdits)
            editor.selectedRange = NSRange(location: 0, length: 0)
            hosted.layOut()
            try sheet.press(.right)
            #expect(editor.selectedRange.location == 1)
            #expect(sheet.elements("viewer-position").first?.value == "1 of 3")
        }

        private enum Leaving: CaseIterable {
            case close
            case nextPhoto
        }

        /// Read from the disk by a book that knows nothing of an unsaved change.
        @Test(arguments: Leaving.allCases)
        private func aCaptionIsOnTheDiskOnceTheReaderGoesOn(_ leaving: Leaving) async throws {
            let (hosted, sheet) = try await opened(at: 0)
            defer { hosted.close() }
            let editor = try await editor(in: sheet, of: hosted)
            editor.selectAll(nil)
            editor.insertText("Half typed")
            #expect(photos[0].caption == "Half typed")
            #expect(test.book.hasUnsavedEdits)
            switch leaving {
            case .close: try sheet.press(.escape)
            case .nextPhoto: try sheet.click(#require(sheet.elements("next-photo").first))
            }
            try await hosted.wait(until: "the caption is saved") { !test.book.hasUnsavedEdits }
            let saved = try test.reopened().snapshot
            let captions = saved.cheeses.flatMap(saved.gallery).map(\.caption)
            #expect(captions.sorted() == ["Board", "Half typed", "Wedge"])
        }

        /// A photo that could not be saved has no original that another context can read.
        @Test func theViewerSaysWhyAnOriginalCannotBeShown() async throws {
            test.disk.isFull = true
            let unsaved = try test.addPhotos(
                "Lost", to: .cheese(brie), picture: .made(width: 60, height: 40)
            )
            let hosted = try HostedView(
                PhotoViewer(
                    book: test.book, photos: unsaved, viewing: PhotoViewing(unsaved[0], among: unsaved)
                ),
                size: CGSize(width: 700, height: 600)
            )
            defer { hosted.close() }
            try await hosted.wait(until: "the viewer says why") {
                hosted.window.elements("viewer-picture").first?.value
                    == "The full-size picture is not on this device."
            }
            #expect(hosted.views(ZoomingView.self).isEmpty)
        }
    }
#endif
