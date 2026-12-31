import CheeseWizCore
import SwiftUI
import Testing

@testable import CheeseWiz

/// A list of cheeses lies under other screens, where what its pictures show can be destroyed.
/// To read a destroyed record can end the app.
@MainActor
struct CheesePictureTests {
    enum Row: CaseIterable {
        case onHome, inSearch
    }

    enum Loss: CaseIterable {
        case ofThePhoto, ofItsTasting
    }

    /// The book could not be read again after the deletion, and so the row still stands for
    /// what was there. Then the reader chooses another theme, and all is drawn once more.
    @Test(arguments: Row.allCases, Loss.allCases)
    func aRowIsDrawnOnceMoreAfterItsPhotoIsDestroyed(row: Row, loss: Loss) async throws {
        let test = try TestOpenBook(cheeses: "Brie")
        try addRatedTastingWithPhoto(to: test)
        let book = try test.reopened()
        let brie = try #require(book.snapshot.cheeses.first)
        let tasting = try #require(book.snapshot.tastings(of: brie).first)
        let photo = try #require(book.snapshot.photos(of: tasting).first)
        let look = Look()
        let hosted = try HostedView(
            Themed(look: look) { try? view(of: row, in: book) },
            size: CGSize(width: 360, height: 120)
        )
        defer { hosted.close() }
        try await wait { try isPhotoThere(in: hosted) }

        test.disk.isUnreadable = true
        book.change { book in
            switch loss {
            case .ofThePhoto: try book.delete(photo)
            case .ofItsTasting: try book.delete(tasting)
            }
        }
        #expect(book.troubles.map(\.kind) == [.reading])
        look.theme = try #require(Theme.all.last)
        try await wait { try !isPhotoThere(in: hosted) }
    }

    /// Only the Deleted list leads to that, and it is read in one with the lists that leave the
    /// cheese out. So no row ever stands for a cheese that is destroyed.
    @Test func aCheeseHasNoRowAnyMoreWhenItCanBeDestroyed() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let book = test.book
        try addRatedTastingWithPhoto(to: test)
        test.disk.isUnreadable = true
        book.delete(try #require(book.lastPage))
        #expect(try names(in: book) == ["Brie"])
        #expect(book.reading.deletedPages.isEmpty)

        test.disk.isUnreadable = false
        book.dealWith(try #require(book.troubles.first))
        #expect(book.reading.deletedPages.map(\.name) == ["Brie"])
        #expect(try names(in: book).isEmpty)
    }

    /// Of the cheeses that Home shows as rated and a search for one of them finds.
    private func names(in book: OpenBook) throws -> Set<String> {
        let rated = try book.reading.homeLists.get().cheeses.rated.map(\.cheese.name)
        let found = try book.reading.searchResults(for: "Brie").get().map(\.cheese.name)
        return Set(rated + found)
    }

    private func addRatedTastingWithPhoto(to test: TestOpenBook) throws {
        let brie = try #require(test.book.lastPage)
        let tasting = try #require(test.book.change { try $0.addTasting(to: brie) })
        test.book.change { _ in tasting.rating = .five }
        try test.addPhotos("Cut", to: .tasting(tasting), picture: .made(width: 400, height: 400))
    }

    @ViewBuilder
    private func view(of row: Row, in book: OpenBook) throws -> some View {
        switch row {
        case .onHome:
            RatedEntry(book: book, rated: try book.reading.homeLists.get().cheeses.rated[0])
        case .inSearch:
            let result = try book.reading.searchResults(for: "Brie").get()[0]
            SearchRow(
                book: book, words: SearchWords(result: result, query: "Brie", kinds: book.kinds),
                isPicked: false, turn: {}
            )
        }
    }

    /// The photo is black all over and takes a twentieth of the row. Words that a theme has in
    /// black take far less.
    private func isPhotoThere(in hosted: HostedView) throws -> Bool {
        try hosted.share(of: (0, 0, 0)) > 0.03
    }

    @Observable
    final class Look {
        var theme = Theme.notebook
    }

    private struct Themed<Content: View>: View {
        let look: Look
        @ViewBuilder let content: Content

        var body: some View {
            content
                .environment(\.theme, look.theme)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // On the Mac what is left clear would be taken for black.
                .background(.white)
        }
    }
}
