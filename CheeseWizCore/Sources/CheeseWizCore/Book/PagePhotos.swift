import Foundation

/// The photos of one page, as its media area and its gallery show them.
public struct PagePhotos {
    /// The picture that stands for the cheese or the recipe, on its page and wherever else it
    /// has one: the one the reader chose, or while none is chosen, or the one chosen is gone,
    /// the first that was added. That is only how the page is read. Nothing is written for
    /// it, so that two devices cannot come to disagree over a choice nobody made.
    public let defaultPhoto: Photo?
    /// The default picture, then the others, the last added first.
    public let all: [Photo]

    init(_ gallery: [Photo], chosen: UUID?) {
        let newestFirst = LogOrder.newestFirst(gallery, dated: \.createdDate)
        let defaultPhoto =
            newestFirst.first { $0.recordIdentifier == chosen } ?? newestFirst.last
        self.defaultPhoto = defaultPhoto
        all = [defaultPhoto].compactMap(\.self) + newestFirst.filter { $0 !== defaultPhoto }
    }
}

extension BookSnapshot {
    public func pagePhotos(of cheese: Cheese) -> PagePhotos {
        PagePhotos(gallery(of: cheese), chosen: cheese.defaultPhotoIdentifier)
    }

    public func pagePhotos(of recipe: Recipe) -> PagePhotos {
        PagePhotos(gallery(of: recipe), chosen: recipe.defaultPhotoIdentifier)
    }

    /// The photos to show in a row with their owner: a page's as above, and those of a tasting
    /// or a journal entry with the last added first.
    public func photosInOrder(of owner: PhotoOwner) -> [Photo] {
        switch owner {
        case .cheese(let cheese): pagePhotos(of: cheese).all
        case .recipe(let recipe): pagePhotos(of: recipe).all
        case .tasting(let tasting):
            LogOrder.newestFirst(photos(of: tasting), dated: \.createdDate)
        case .journalEntry(let entry):
            LogOrder.newestFirst(photos(of: entry), dated: \.createdDate)
        }
    }
}
