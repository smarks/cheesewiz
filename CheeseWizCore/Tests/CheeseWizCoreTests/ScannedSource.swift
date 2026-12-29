import Foundation

/// Swift source with its comments and the contents of its strings blanked out, so that a
/// search finds only code. Blanks are spaces and line breaks stay, so every position is
/// the same as in the original.
struct ScannedSource {
    private let original: [Character]
    private(set) var code: [Character]
    /// The string literals that hold something, delimiters included.
    private(set) var literals: [Range<Int>] = []

    init(_ source: String) {
        original = Array(source)
        code = original
        var position = 0
        scanCode(from: &position, insideInterpolation: false)
    }

    // MARK: Scanning

    private mutating func scanCode(from position: inout Int, insideInterpolation: Bool) {
        var depth = 0
        while position < original.count {
            if starts(with: "//", at: position) {
                while position < original.count, !original[position].isNewline {
                    blank(position)
                    position += 1
                }
            } else if starts(with: "/*", at: position) {
                skipBlockComment(from: &position)
            } else if let delimiter = openingDelimiter(at: position) {
                scanString(from: &position, delimiter: delimiter, isNested: insideInterpolation)
            } else {
                let character = original[position]
                if insideInterpolation {
                    if character == "(" { depth += 1 }
                    if character == ")" {
                        if depth == 0 { return }
                        depth -= 1
                    }
                }
                position += 1
            }
        }
    }

    private mutating func skipBlockComment(from position: inout Int) {
        var depth = 0
        repeat {
            let opens = starts(with: "/*", at: position)
            let closes = starts(with: "*/", at: position)
            depth += opens ? 1 : closes ? -1 : 0
            for _ in 0..<(opens || closes ? 2 : 1) where position < original.count {
                blank(position)
                position += 1
            }
        } while depth > 0 && position < original.count
    }

    /// The quotes and number signs that open a string here, such as `"`, `"""` or `#"`.
    private func openingDelimiter(at position: Int) -> (pounds: Int, quotes: Int)? {
        var quote = position
        while quote < original.count, original[quote] == "#" { quote += 1 }
        guard quote < original.count, original[quote] == "\"" else { return nil }
        return (quote - position, starts(with: "\"\"\"", at: quote) ? 3 : 1)
    }

    private mutating func scanString(
        from position: inout Int,
        delimiter: (pounds: Int, quotes: Int),
        isNested: Bool
    ) {
        let start = position
        let pounds = String(repeating: "#", count: delimiter.pounds)
        let closing = String(repeating: "\"", count: delimiter.quotes) + pounds
        let escape = "\\" + pounds
        position += closing.count
        let contents = position
        while position < original.count, !starts(with: closing, at: position) {
            // Only a string in three quotes spans lines. This was not a string, but a quote
            // in a regular expression.
            if delimiter.quotes == 1, original[position].isNewline { return }
            if starts(with: escape + "(", at: position) {
                let interpolation = position
                position += escape.count + 1
                scanCode(from: &position, insideInterpolation: true)
                for index in interpolation..<position { blank(index) }
            } else {
                let step = starts(with: escape, at: position) ? escape.count + 1 : 1
                for _ in 0..<step where position < original.count {
                    blank(position)
                    position += 1
                }
            }
        }
        let isEmpty = position == contents
        position = min(position + closing.count, original.count)
        if !isEmpty, !isNested { literals.append(start..<position) }
    }

    private func starts(with text: String, at position: Int) -> Bool {
        original[position...].starts(with: text)
    }

    private mutating func blank(_ position: Int) {
        if !code[position].isNewline { code[position] = " " }
    }

    // MARK: Asking about a position

    func matches(of pattern: String) -> [Range<Int>] {
        let text = String(code)
        let expression = try! NSRegularExpression(pattern: pattern)
        let whole = NSRange(text.startIndex..., in: text)
        return expression.matches(in: text, range: whole).map { result in
            let range = Range(result.range, in: text)!
            let start = text.distance(from: text.startIndex, to: range.lowerBound)
            return start..<(start + text[range].count)
        }
    }

    func violation(of rule: String, at range: Range<Int>) -> SourceRules.Violation {
        SourceRules.Violation(
            line: code[..<range.lowerBound].count(where: \.isNewline) + 1,
            rule: rule,
            match: String(original[range])
        )
    }

    func originalLine(at position: Int) -> String {
        let start = original[..<position].lastIndex(where: \.isNewline).map { $0 + 1 } ?? 0
        let end = original[position...].firstIndex(where: \.isNewline) ?? original.count
        return String(original[start..<end]).trimmingCharacters(in: .whitespaces)
    }

    /// Names written with nothing before their dot, such as `.red`, whose type the
    /// compiler works out. A dot that carries on an expression is not one of them, even
    /// on a line of its own.
    func leadingDots() -> [(name: String, range: Range<Int>)] {
        code.indices.compactMap { dot in
            guard code[dot] == ".", dot + 1 < code.count, isNamePart(code[dot + 1]) else {
                return nil
            }
            if dot > 0, "?!".contains(code[dot - 1]) { return nil }
            if let before = code[..<dot].lastIndex(where: { !$0.isWhitespace }) {
                let word = name(endingAt: before)
                let isKeyword = ["return", "in", "case", "else"].contains(word)
                if !word.isEmpty, !isKeyword { return nil }
                if ")]}\".\\>".contains(code[before]) { return nil }
            }
            let end = code[(dot + 1)...].firstIndex { !isNamePart($0) } ?? code.count
            return (String(code[(dot + 1)..<end]), dot..<end)
        }
    }

    /// Whether this name, with any arguments it has, is one side of a comparison.
    func isCompared(_ range: Range<Int>) -> Bool {
        let before = String(code[..<range.lowerBound].suffix(80))
        if before.contains(/([=!<>]=|[<>])\s*$/) { return true }
        var end = range.upperBound
        if end < code.count, code[end] == "(" {
            var depth = 0
            repeat {
                depth += code[end] == "(" ? 1 : code[end] == ")" ? -1 : 0
                end += 1
            } while depth > 0 && end < code.count
        }
        return String(code[end...].prefix(80)).contains(/^\s*([=!<>]=|[<>])/)
    }

    /// The call whose argument this position is in, and that argument's label.
    func enclosingCall(of position: Int) -> (name: String, label: String?)? {
        var depth = 0
        var argumentStart: Int?
        var index = position - 1
        while index >= 0 {
            switch code[index] {
            case ")", "]", "}":
                depth += 1
            case "[", "{":
                if depth == 0 { return nil }
                depth -= 1
            case ",":
                if depth == 0, argumentStart == nil { argumentStart = index + 1 }
            case "(":
                if depth == 0 {
                    let argument = code[(argumentStart ?? index + 1)..<position]
                    return (name(endingAt: index - 1), label(of: argument))
                }
                depth -= 1
            default:
                break
            }
            index -= 1
        }
        return nil
    }

    private func label(of argument: ArraySlice<Character>) -> String? {
        let words = String(argument).split(separator: ":", omittingEmptySubsequences: false)
        guard words.count > 1 else { return nil }
        let label = words[0].trimmingCharacters(in: .whitespacesAndNewlines)
        return !label.isEmpty && label.allSatisfy(isNamePart) ? label : nil
    }

    private func name(endingAt end: Int) -> String {
        var start = end
        while start >= 0, isNamePart(code[start]) { start -= 1 }
        if start >= 0, code[start] == "#" { start -= 1 }
        return start < end ? String(code[(start + 1)...end]) : ""
    }

    private func isNamePart(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }
}
