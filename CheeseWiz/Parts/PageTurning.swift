import CheeseWizCore
import SwiftUI

/// The arrow that turns the page one way.
struct PageTurnButton: View {
    let book: OpenBook
    let direction: PageDirection

    var body: some View {
        let turn = book.pageTurn(direction)
        Button {
            book.turnPage(direction)
        } label: {
            Label(direction.title, systemImage: direction.symbolName).labelStyle(.iconOnly)
        }
        .disabled(turn.block != nil)
        .accessibilityHint(turn.block.map { Text($0.reason) } ?? Text(verbatim: ""))
        .accessibilityIdentifier(direction == .previous ? "previous-page" : "next-page")
    }
}

/// "page 9 of 40", and the reason when an arrow is disabled.
struct PagePosition: View {
    let book: OpenBook
    let cheese: Cheese

    var body: some View {
        Text(position).quietText().accessibilityIdentifier("page-position")
    }

    private var position: LocalizedStringResource {
        guard let number = book.snapshot.pageNumber(of: cheese) else {
            return PageTurnBlock.notNumbered.reason
        }
        let count = book.snapshot.cheeses.count
        let block = book.pageTurn(.previous).block ?? book.pageTurn(.next).block
        guard let block else { return .turnPosition(number, count) }
        return .turnPositionAtEnd(number, count, String(localized: block.reason))
    }
}

extension PageTurn {
    /// Nil when there is a page to turn to.
    var block: PageTurnBlock? {
        switch self {
        case .page: nil
        case .blocked(let block): block
        }
    }
}

extension PageTurnBlock {
    var reason: LocalizedStringResource {
        switch self {
        case .firstPage: .turnFirstPage
        case .lastPage: .turnLastPage
        case .onlyPage: .turnOnlyPage
        case .noPageOpen: .turnNoPageOpen
        case .notNumbered: .turnNotNumbered
        }
    }
}

extension PageDirection {
    var title: LocalizedStringResource {
        self == .previous ? .turnPrevious : .turnNext
    }

    var symbolName: String {
        self == .previous ? "chevron.backward" : "chevron.forward"  // not displayed
    }
}
