import Foundation

extension [String] {
    /// The words one after another. A comma would not keep them apart: the names of regions
    /// have commas in them, as in “Piedmont, Italy”, and those of recipes can.
    var inOneLine: String { joined(separator: String(localized: .listSeparator)) }
}
