/// What a change in the name field comes to. The field is one that grows with a long name,
/// so it takes a line break where Return is pressed; a name is kept on one line.
struct NameEdit: Equatable {
    let name: String
    /// Return was pressed, or what was pasted ends in a line break.
    let endsTyping: Bool

    init(from name: String, to typed: String) {
        let start = zip(name, typed).prefix { $0 == $1 }.count
        let ends = zip(name.dropFirst(start).reversed(), typed.dropFirst(start).reversed())
        let end = ends.prefix { $0 == $1 }.count
        let inserted = typed.dropFirst(start).dropLast(end)
        endsTyping = inserted.last?.isNewline == true
        if endsTyping, inserted.count == 1 {
            // Return alone. What was selected stays too, as in a field of one line.
            self.name = name
        } else {
            let lines = typed.split(whereSeparator: \.isNewline)
            self.name = lines.joined(separator: " ")  // not displayed
        }
    }
}
