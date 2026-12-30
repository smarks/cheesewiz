extension Cheese {
    /// Whether the name puts anything on the page. One of spaces, or of characters that
    /// are never drawn, does not, and a screen shows such a cheese as not yet named.
    public var hasNameToShow: Bool { TypedName(showing: name) != nil }
}
