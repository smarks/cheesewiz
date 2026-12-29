import Foundation

/// The rules the source outside the theme has to keep: colors and fonts come from the
/// theme, and in the app target displayed text comes from the String Catalog.
struct SourceRules {
    struct Violation: Equatable, CustomStringConvertible {
        let line: Int
        let rule: String
        let match: String
        var description: String { "line \(line): \(rule): \(match)" }
    }

    /// Whether every string literal has to be accounted for, as it does in the app target.
    /// `CheeseWizCore` has no views, and its strings are keys and data.
    let checksText: Bool

    func violations(in source: String) -> [Violation] {
        let scanned = ScannedSource(source)
        var found = Self.patternViolations(in: scanned)
        found += Self.styleArgumentViolations(in: scanned)
        if checksText { found += Self.textViolations(in: scanned) }
        // Two rules can point at one place; one report of it is enough.
        var seen = Set<String>()
        return found.sorted { $0.line < $1.line }
            .filter { seen.insert("\($0.line) \($0.rule)").inserted }
    }

    // MARK: Names that belong to the theme files

    /// Naming one of these types is enough to be caught, so a view cannot declare a color
    /// or a style of its own; what is left is the short form handed to a modifier.
    private static let patterns = [
        ("color", #"\b(Color|UIColor|NSColor|CGColor|Material|\w*Gradient)\b"#),
        ("color", #"\b(\w*ShapeStyle|BackgroundStyle|ForegroundStyle)\b|#colorLiteral\b"#),
        // `ThemeColor` as a type is fine; making one is not.
        ("color", #"\bThemeColor\s*[(.]"#),
        ("font", #"\b(Font|UIFont|NSFont|CTFont)\b|\\\.font\b"#),
        // Attributes of an `AttributedString`.
        ("color", #"\.(foregroundColor|backgroundColor)\s*=\s*\."#),
        ("font", #"\.font\s*=\s*\."#),
        (
            "font",
            #"\.(fontDesign|fontWeight|fontWidth|bold|italic|monospaced|monospacedDigit)\s*\("#
        ),
    ]

    private static func patternViolations(in source: ScannedSource) -> [Violation] {
        patterns.flatMap { rule, pattern in
            source.matches(of: pattern).map { source.violation(of: rule, at: $0) }
        }
    }

    // MARK: Short forms, such as `.red` and `.body`

    private static let styleModifiers: Set<String> = [
        "foregroundStyle", "foregroundColor", "accentColor", "tint", "background", "backgroundStyle",
        "fill", "stroke", "strokeBorder", "border", "shadow", "overlay", "colorMultiply",
        "listRowBackground", "listRowSeparatorTint", "listSectionSeparatorTint",
        "listItemTint", "containerBackground", "presentationBackground",
        "toolbarBackground", "underline", "strikethrough", "style",
    ]
    /// The arguments of those that take a style; `nil` is an argument with no label.
    private static let styleLabels: Set<String?> = [nil, "color", "with"]
    /// Values these take that are not raw colors: the visibilities of `toolbarBackground`,
    /// and the wrapper a `Canvas` needs around a theme color.
    private static let harmlessValues: Set<String> = ["visible", "hidden", "automatic", "style"]

    private static func styleArgumentViolations(in source: ScannedSource) -> [Violation] {
        source.leadingDots().compactMap { dot in
            guard !source.isCompared(dot.range),
                let call = source.enclosingCall(of: dot.range.lowerBound)
            else { return nil }
            if call.name == "font" || (call.name == "weight" && call.label == nil) {
                return source.violation(of: "font", at: dot.range)
            }
            if styleModifiers.contains(call.name), styleLabels.contains(call.label),
                !harmlessValues.contains(dot.name)
            {
                return source.violation(of: "color", at: dot.range)
            }
            return nil
        }
    }

    // MARK: Text

    /// A string literal in the app target is one of these, or is empty, or ends on a
    /// line that has at its end the comment `// not displayed`. Anything else belongs in the
    /// String Catalog.
    private static let undisplayedCalls: Set<String> = ["accessibilityIdentifier", "#Preview"]
    private static let undisplayedLabels: Set<String> = ["systemName", "systemImage"]
    private static let undisplayedMark = "// not displayed"

    private static func textViolations(in source: ScannedSource) -> [Violation] {
        source.literals.compactMap { literal in
            if source.originalLine(at: literal.upperBound - 1).hasSuffix(undisplayedMark) {
                return nil
            }
            if let call = source.enclosingCall(of: literal.lowerBound) {
                if undisplayedCalls.contains(call.name) { return nil }
                if let label = call.label, undisplayedLabels.contains(label) { return nil }
            }
            return source.violation(of: "text", at: literal)
        }
    }
}
