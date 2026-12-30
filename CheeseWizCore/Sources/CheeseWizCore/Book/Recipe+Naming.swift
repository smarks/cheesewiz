extension Recipe {
    /// Whether the name puts anything on the page; see `Cheese.hasNameToShow`.
    public var hasNameToShow: Bool { TypedName(showing: name) != nil }
}
