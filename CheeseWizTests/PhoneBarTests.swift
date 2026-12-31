#if os(iOS)
    import CheeseWizCore
    import SwiftUI
    import Testing
    import UIKit

    @testable import CheeseWiz

    /// The bars on the narrowest phone there is: 320 points, which an iPhone has when its
    /// display is set to show everything larger. No simulator is that narrow.
    @MainActor
    struct PhoneBarTests {
        private let book: OpenBook
        /// It has the longest name of the two, for Back to show.
        private let mozzarella: Cheese
        private let zamorano: Cheese

        init() throws {
            book = try TestOpenBook(cheeses: "Mozzarella di Bufala Campana", "Zamorano").book
            (mozzarella, zamorano) = (book.snapshot.cheeses[0], book.snapshot.cheeses[1])
        }

        @Test(arguments: [CGFloat(320), 375], [DynamicTypeSize.large, .accessibility5])
        func everyButtonIsInTheBarWithHomeAndBackAtItsLeft(
            width: CGFloat, typeSize: DynamicTypeSize
        ) async throws {
            let pencil = Pencil()
            let window = try UIWindow.showing(
                WithPencil(pencil: pencil, root: BookRoot(opener: BookOpener { book }))
                    .environment(\.horizontalSizeClass, .compact)
                    .dynamicTypeSize(typeSize),
                size: CGSize(width: width, height: 568)
            )
            defer { window.isHidden = true }
            let page = Bar(
                left: ["Home", "Home", "Contents"], right: ["Search", "New cheese"],
                inMenu: width == 320 && typeSize.isAccessibilitySize ? ["Search", "New cheese"] : []
            )
            try await expect(page, in: window)

            // The name has a check mark of its own in sight, and the tags have none.
            try await pencil.open(CheesePageField.name, in: window)
            try await expect(page, in: window)
            try await pencil.open(CheesePageField.tags, in: window)
            let isCrowded = width == 320 || typeSize.isAccessibilitySize
            let whileTyping = (isCrowded ? [] : page.right) + ["Finish editing tags"]
            try await expect(Bar(left: page.left, right: whileTyping), in: window)
            window.endEditing(true)
            try await expect(page, in: window)

            book.open(.tastings(mozzarella))
            try await expect(
                Bar(left: ["Home", mozzarella.name], right: ["New tasting"]), in: window
            )
            book.goBack()
            try await expect(page, in: window)
            book.openContents()
            let contents = Bar(left: ["Home", mozzarella.name], right: ["New cheese"])
            try await expect(contents, in: window)

            // A screen goes and the page under it changes in one step, and back again.
            let recipe = try #require(book.change { try $0.addRecipe(kind: .dish, for: zamorano) })
            recipe.rename(to: "Soup")
            book.open(.recipe(recipe))
            try await expect(Bar(left: ["Home", "Contents"], right: []), in: window)
            window.endEditing(true)
            book.turn(to: zamorano)
            try await expect(
                Bar(left: ["Home", "Soup", "Contents"], right: page.right, inMenu: page.inMenu),
                in: window
            )
            book.goBack()
            try await expect(Bar(left: ["Home", "Contents"], right: []), in: window)
            book.goBack()
            try await expect(contents, in: window)
        }

        /// The titles of the buttons at either side, and of those that are not in sight but in
        /// the menu that iOS makes of what the bar has no room for.
        private struct Bar: Equatable {
            var left: [String]
            var right: [String]
            var inMenu: [String] = []
        }

        private func expect(
            _ expected: Bar, in window: UIWindow,
            sourceLocation: SourceLocation = #_sourceLocation
        ) async throws {
            var found: Bar?
            do {
                try await wait {
                    found = window.all(UINavigationBar.self).first.flatMap(read)
                    return found == expected
                }
            } catch {
                Issue.record(
                    "the bar is \(String(describing: found)), not \(expected)",
                    sourceLocation: sourceLocation
                )
                throw error
            }
        }

        /// By title: SwiftUI gives the buttons their identifiers only while something such as
        /// a UI test asks for them.
        private func read(_ bar: UINavigationBar) -> Bar? {
            guard let item = bar.topItem else { return nil }
            // What only makes room between two buttons has no title.
            let left = item.leadingItemGroups.flatMap { $0.barButtonItems }.filter { $0.title != nil }
            let right = item.trailingItemGroups.flatMap { $0.barButtonItems }.filter { $0.title != nil }
            let images = bar.all(UIImageView.self).compactMap { $0.image }
            let inMenu = (left + right).filter { button in
                button.customView?.isDescendant(of: bar) != true
                    && !images.contains { $0 === button.image }
            }
            func titles(_ buttons: [UIBarButtonItem]) -> [String] { buttons.compactMap { $0.title } }
            return Bar(left: titles(left), right: titles(right), inMenu: titles(inMenu))
        }
    }
#endif
