import Foundation
import Testing

struct SourceRulesTests {
    private let appRules = SourceRules.appTarget

    @Test func theSourceKeepsTheRules() throws {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent()  // CheeseWizCoreTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // CheeseWizCore
            .deletingLastPathComponent()  // the repository
        let appFiles = try swiftFiles(under: root.appending(path: "CheeseWiz"))
        let coreFolder = root.appending(path: "CheeseWizCore/Sources/CheeseWizCore")
        let coreFiles = try swiftFiles(under: coreFolder)
        let themeFiles = try swiftFiles(under: coreFolder.appending(path: "Theme"))

        // An empty list would pass without checking anything.
        #expect(!appFiles.isEmpty)
        #expect(!themeFiles.isEmpty)

        let checks =
            appFiles.map { ($0, appRules) }
            + coreFiles.filter { !themeFiles.contains($0) }.map { ($0, SourceRules.core) }
        for (file, rules) in checks {
            let source = try String(contentsOf: file, encoding: .utf8)
            for violation in rules.violations(in: source) {
                Issue.record("\(file.lastPathComponent) \(violation)")
            }
        }
    }

    @Test(arguments: [
        "Color.red",
        "Color(red: 1, green: 0, blue: 0)",
        "let shade: UIColor",
        "ThemeColor(light: 0, dark: 0, lightHighContrast: 0, darkHighContrast: 0)",
        "Text(name).foregroundStyle(.red)",
        "Text(name).foregroundStyle(\n    .secondary\n)",
        "Text(name).foregroundStyle(.placeholder)",
        "Text(name).foregroundColor(isOn ? .red : nil)",
        "row.background(.thinMaterial)",
        "row.background(.background)",
        "Toggle(isOn: $on) {}\n    .tint(isOn ? .green : theme.colors.accent)",
        "Circle().fill(.separator)",
        "row.accentColor(.red)",
        "context.stroke(path, with: .style(.red), lineWidth: 1)",
        "text.foregroundColor = .red",
        "Circle().shadow(color: .black, radius: 2)",
        "Circle().fill(AnyShapeStyle(.link))",
        "Text(name).foregroundStyle(kind == .milk ? .separator : theme.colors.ink)",
        "Text(name).foregroundStyle(HierarchicalShapeStyle.secondary)",
        "row.background(BackgroundStyle())",
        "var shade: some ShapeStyle { .separator }",
        "LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom)",
        "context.fill(path, with: .color(.red))",
    ])
    func aRawColorIsCaught(source: String) {
        #expect(appRules.violations(in: source).map(\.rule) == ["color"])
    }

    @Test(arguments: [
        "Font.system(size: 12)",
        "Text(name).font(.body)",
        "Text(name).font(\n    .title\n)",
        "Text(name).font(isOn ? .title : .body)",
        "Text(name).font(theme.fonts.body.weight(.semibold))",
        "Text(name).font(theme.fonts.body.weight(isOn ? .semibold : .regular))",
        "text.font = .body",
        "Text(name).bold()",
        "let title = ThemeFont(.title, family: name)",
        #"row.environment(\.font, theme.fonts.body)"#,
    ])
    func aRawFontIsCaught(source: String) {
        #expect(appRules.violations(in: source).map(\.rule) == ["font"])
    }

    @Test(arguments: [
        #"Text("Cheese")"#,
        #"Text(isOn ? "New" : name)"#,
        #"Text(verbatim: "Cheese")"#,
        #"Text(String(localized: "Delete cheese"))"#,
        #"let title: LocalizedStringKey = "Cheese""#,
        #"Button("Delete", role: .destructive) {}"#,
        #"ShareLink("Share", item: page)"#,
        #"list.searchable(text: $query, prompt: "Search")"#,
        #"Label("Delete", systemImage: "trash")"#,
        ##"Text(#"A "raw" string"#)"##,
        "Text(\"\"\"\n    A 12\" wheel\n    \"\"\")",
        #"Text("\(count) cheeses")"#,
    ])
    func literalTextIsCaught(source: String) {
        #expect(appRules.violations(in: source).map(\.rule) == ["text"])
    }

    /// Every way the app target could come by a model context, or reach the store without
    /// naming one.
    @Test(arguments: [
        "@Query var cheeses: [Cheese]",
        #"@Query(sort: \Cheese.name) private var cheeses: [Cheese]"#,
        "let everyPage = FetchDescriptor<Cheese>()",
        #"@Environment(\.modelContext) private var store"#,
        "let store = ModelContext(container)",
        "func load(from store: ModelContext) {}",
        "container.mainContext.insert(cheese)",
        "let pages = try container.mainContext.fetch(.init())",
        "cheese.modelContext?.delete(cheese)",
        "try modelContext.delete(model: Cheese.self)",
        "try container.erase()",
        "container.deleteAllData()",
        "@ModelActor actor Worker {}",
        "actor Worker: ModelActor {}",
        "let executor = DefaultSerialModelExecutor(modelContext: store)",
        "let executor: any SerialModelExecutor = worker.executor",
        "nonisolated let modelExecutor: any Executor",
        "BookRoot().modelContainer(container)",
        "BookRoot().modelContainer(for: Cheese.self)",
        "let container = try ModelContainer(for: Cheese.self)",
        "let settings = ModelConfiguration(cloudKitDatabase: .automatic)",
        "let pages: Query<Cheese, [Cheese]>",
        "let container = try ModelContainer.init(for: Cheese.self)",
        "let container: ModelContainer = try .init(for: Cheese.self)",
        "let settings: ModelConfiguration = .init(isStoredInMemoryOnly: true)",
        "let store = try DefaultStore(settings, migrationPlan: nil)",
        "struct Settings: DataStoreConfiguration {}",
        "let page = await worker[identifier, as: Cheese.self]",
        "let page = self[cheese.persistentModelID, as: Cheese.self]",
        "let store = NSManagedObjectContext(.mainQueue)",
        "let stack = NSPersistentCloudKitContainer(name: name)",
        "let request = NSFetchRequest<NSManagedObject>(entityName: name)",
    ])
    func aReachForTheStoreIsCaughtInTheAppTarget(source: String) {
        #expect(appRules.violations(in: source).map(\.rule) == ["store"])
        #expect(SourceRules.core.violations(in: source) == [])
    }

    @Test(arguments: [
        "Text(name).foregroundStyle(theme.colors.ink)",
        "Text(name)\n    .foregroundStyle(theme.colors.ink)",
        "Button(.save) {}\n    .tint(theme.colors.accent)",
        "row.background(theme.colors.paper, in: .rect(cornerRadius: 8))",
        "row.background(alignment: .leading) { picture }",
        "bar.toolbarBackground(.visible, for: .navigationBar)",
        "Text(name).font(theme.fonts.body)",
        "Text(name).font(isOn ? theme.fonts.title : theme.fonts.body)",
        "let font: ThemeFont",
        "Text(.placeholderTitle)",
        "let book = Book(container: container)",
        "try book.delete(cheese)",
        "try book.save()",
        "names.insert(cheese.name)",
        "let container = try BookContainer.make(at: .inMemory, sync: .off)",
        "let query = queryText",
        "// @Query would go around the book",
        #"row.accessibilityIdentifier("modelContext")"#,
        "Text(cheese.name)",
        "Button(.delete, role: .destructive) {}",
        "let color: ThemeColor",
        "Text(name).foregroundStyle(status == .tried ? theme.colors.ink : theme.colors.rule)",
        "Text(name).foregroundStyle(\n    .tried == status\n        ? theme.colors.ink\n        : theme.colors.rule\n)",
        "row.background(selection == .cheese(id) ? theme.colors.chipFill : theme.colors.paper)",
        "row.tint(scheme != .dark ? theme.colors.accent : theme.colors.ink)",
        "Text(name).font(size == .large ? theme.fonts.title : theme.fonts.body)",
        "Text(name).font(typeSize >= .accessibility1 ? theme.fonts.body : theme.fonts.title)",
        "Text(name).font(typeSize < .accessibility1 ? theme.fonts.title : theme.fonts.body)",
        "context.stroke(path, with: .style(theme.colors.ink), lineWidth: 1)",
        "Button(.clear) {}",
        "if case .primary = slot, other == .secondary {}",
        "let order = [.primary: 1, .secondary: 2]",
        "cheese.weight(in: .grams)",
        "switch slot {\ncase .primary: first\ncase .secondary, .tertiary: second\n}",
        "record.primary",
        "record?.primary",
        "// Color.red",
        "/* .font(.body) /* nested */ Color.red */",
        #"Image(systemName: isOn ? "star.fill" : "star")"#,
        #"Label(.delete, systemImage: "trash")"#,
        #"row.accessibilityIdentifier("cheese-\(cheese.slug)")"#,
        ##"#Preview("Notebook") {}"##,
        #"@AppStorage("theme") var theme = ""  // not displayed"#,
        "let query = \"\"\"\n    kind\n    \"\"\"  // not displayed",
    ])
    func allowedSourcePasses(source: String) {
        #expect(appRules.violations(in: source) == [])
    }

    /// Each of these once left the scanner inside a string that had ended, or outside one
    /// that had not, and hid what followed.
    @Test(arguments: [
        ##"let pattern = #"\d\"#"##,
        "let wheel = \"\"\"\n    a 12\" wheel\n    \"\"\"",
        #"let list = "\(names.joined(separator: ", "))""#,
        #"let quoted = "a \" quote""#,
        "/* a \" quote */",
        #"let quote = /"/"#,
    ])
    func codeAfterAStringOrCommentIsStillRead(source: String) {
        let rules = SourceRules.core
        #expect(rules.violations(in: source + "\nlet shade = Color.red").count == 1)
        #expect(rules.violations(in: source) == [])
    }

    @Test func aViolationNamesItsLine() {
        let source = "/* one\ntwo */\nlet shade = Color.red\n"
        #expect(appRules.violations(in: source).map(\.line) == [3])
    }

    private func swiftFiles(under folder: URL) throws -> [URL] {
        let folderPath = folder.path(percentEncoded: false)
        return try FileManager.default.subpathsOfDirectory(atPath: folderPath)
            .filter { $0.hasSuffix(".swift") }
            .map { folder.appending(path: $0) }
    }
}
