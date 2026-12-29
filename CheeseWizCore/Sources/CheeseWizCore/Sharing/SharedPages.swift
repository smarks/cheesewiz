import Foundation

// What the renderer prints. Every text is as it will be read: the app has chosen it, put
// it in order and formatted its dates. A text that is blank, a photo that is `nil` and a
// list that is empty leave nothing on the page, not even their label.

/// A cheese's page, with whatever else of the cheese is to be shared.
public struct SharedCheese: Sendable {
    public var name: String
    /// The default image.
    public var image: SharedPhoto?
    public var map: SharedPhoto?
    public var about: String
    public var attributes: [SharedAttribute]
    public var tags: [String]
    public var recipes: [SharedRecipe]
    public var tastings: [SharedTasting]
    public var batches: [SharedBatch]
    /// The contact sheet.
    public var photos: [SharedPhoto]

    public init(
        name: String,
        image: SharedPhoto? = nil,
        map: SharedPhoto? = nil,
        about: String = "",
        attributes: [SharedAttribute] = [],
        tags: [String] = [],
        recipes: [SharedRecipe] = [],
        tastings: [SharedTasting] = [],
        batches: [SharedBatch] = [],
        photos: [SharedPhoto] = []
    ) {
        self.name = name
        self.image = image
        self.map = map
        self.about = about
        self.attributes = attributes
        self.tags = tags
        self.recipes = recipes
        self.tastings = tastings
        self.batches = batches
        self.photos = photos
    }
}

/// One of the cheese's attributes, such as "Milk", and the values chosen for it.
public struct SharedAttribute: Sendable {
    public var label: String
    public var values: [String]

    public init(label: String, values: [String]) {
        self.label = label
        self.values = values
    }
}

public struct SharedPhoto: Sendable {
    public var caption: String
    /// Whom the photo is by and under which license, as it has to be printed. It comes
    /// right under the photo, before the caption.
    public var credit: String
    /// Gives the bytes of the original, in any format Image I/O reads. It is called when
    /// the photo is drawn, one photo after another, so that one original is in memory at a
    /// time. If it throws, or what it gives is no image, the photo's place says so.
    public var original: @Sendable () async throws -> Data

    public init(
        caption: String = "",
        credit: String = "",
        original: @escaping @Sendable () async throws -> Data
    ) {
        self.caption = caption
        self.credit = credit
        self.original = original
    }
}

public struct SharedRecipe: Sendable {
    public var name: String
    /// "Dish" or "Make", as the app words it.
    public var kind: String
    public var image: SharedPhoto?
    public var cheeses: [String]
    public var ingredients: String
    public var steps: String

    public init(
        name: String,
        kind: String = "",
        image: SharedPhoto? = nil,
        cheeses: [String] = [],
        ingredients: String = "",
        steps: String = ""
    ) {
        self.name = name
        self.kind = kind
        self.image = image
        self.cheeses = cheeses
        self.ingredients = ingredients
        self.steps = steps
    }
}

public struct SharedTasting: Sendable {
    public var date: String
    /// Such as "★★★★☆".
    public var rating: String
    public var bought: String
    public var notes: String
    public var photos: [SharedPhoto]

    public init(
        date: String,
        rating: String = "",
        bought: String = "",
        notes: String = "",
        photos: [SharedPhoto] = []
    ) {
        self.date = date
        self.rating = rating
        self.bought = bought
        self.notes = notes
        self.photos = photos
    }
}

public struct SharedBatch: Sendable {
    /// Such as "Batch of 3 Oct 2026".
    public var name: String
    public var madeOn: String
    public var recipe: String
    public var milkSource: String
    public var aging: String
    public var journal: [SharedJournalEntry]
    public var verdict: SharedVerdict?

    public init(
        name: String,
        madeOn: String = "",
        recipe: String = "",
        milkSource: String = "",
        aging: String = "",
        journal: [SharedJournalEntry] = [],
        verdict: SharedVerdict? = nil
    ) {
        self.name = name
        self.madeOn = madeOn
        self.recipe = recipe
        self.milkSource = milkSource
        self.aging = aging
        self.journal = journal
        self.verdict = verdict
    }
}

public struct SharedJournalEntry: Sendable {
    public var date: String
    public var text: String
    public var photos: [SharedPhoto]

    public init(date: String, text: String = "", photos: [SharedPhoto] = []) {
        self.date = date
        self.text = text
        self.photos = photos
    }
}

public struct SharedVerdict: Sendable {
    public var openedOn: String
    /// Such as "★★★★☆".
    public var rating: String
    public var notes: String

    public init(openedOn: String = "", rating: String = "", notes: String = "") {
        self.openedOn = openedOn
        self.rating = rating
        self.notes = notes
    }
}

/// The words the renderer adds. The app fills them from its String Catalog, so a missing
/// one does not compile there.
public struct SharedLabels: Sendable {
    public var description: String
    public var attributes: String
    public var tags: String
    public var recipes: String
    public var tastings: String
    public var makes: String
    public var photos: String
    public var cheeses: String
    public var ingredients: String
    public var steps: String
    public var bought: String
    public var madeOn: String
    public var recipe: String
    public var milkSource: String
    public var aging: String
    public var journal: String
    public var verdict: String
    public var opened: String
    /// Stands in the place of a photo that cannot be read.
    public var missingPhoto: String
    /// The number of a page and how many there are, such as "2 / 5".
    public var pageNumber: @Sendable (_ page: Int, _ count: Int) -> String

    public init(
        description: String,
        attributes: String,
        tags: String,
        recipes: String,
        tastings: String,
        makes: String,
        photos: String,
        cheeses: String,
        ingredients: String,
        steps: String,
        bought: String,
        madeOn: String,
        recipe: String,
        milkSource: String,
        aging: String,
        journal: String,
        verdict: String,
        opened: String,
        missingPhoto: String,
        pageNumber: @escaping @Sendable (_ page: Int, _ count: Int) -> String
    ) {
        self.description = description
        self.attributes = attributes
        self.tags = tags
        self.recipes = recipes
        self.tastings = tastings
        self.makes = makes
        self.photos = photos
        self.cheeses = cheeses
        self.ingredients = ingredients
        self.steps = steps
        self.bought = bought
        self.madeOn = madeOn
        self.recipe = recipe
        self.milkSource = milkSource
        self.aging = aging
        self.journal = journal
        self.verdict = verdict
        self.opened = opened
        self.missingPhoto = missingPhoto
        self.pageNumber = pageNumber
    }
}
