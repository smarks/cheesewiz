import CheeseWizCore

enum PageDirection {
    case previous
    case next
}

/// What turning the page would do: open a page, or nothing, for a reason the arrow shows.
enum PageTurn: Equatable {
    case page(Cheese)
    case blocked(PageTurnBlock)
}

enum PageTurnBlock {
    case firstPage
    case lastPage
    case onlyPage
    /// The reader is in Contents.
    case noPageOpen
    /// The page is new, and the book could not be read again since it was made.
    case notNumbered
}
