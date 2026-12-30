/// How many cheeses use the values of a list, for Settings → Lists.
extension BookSnapshot {
    /// The number of pages that show each value of one kind. A value that no page shows is
    /// left out. The pages are gone through once for the whole list, so ask once for each
    /// snapshot and not once for each value.
    public func pageCounts(ofKind kind: AttributeKind) -> [AttributeValue: Int] {
        var counts: [AttributeValue: Int] = [:]
        for cheese in cheeses {
            for value in values(tickedOn: cheese) where value.kindKey == kind.key {
                counts[value, default: 0] += 1
            }
        }
        return counts
    }

    /// The number of pages that show any of these values: of two, those that will show the
    /// one kept when they are merged.
    public func pageCount(showingAnyOf values: [AttributeValue]) -> Int {
        Set(values.flatMap(cheeses(tickedWith:))).count
    }
}
