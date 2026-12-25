//
//  YAMLTaggedValueTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Values that a YAML tag makes something else than they look: `!!set {a}` is a set, not a block (#342).
//

import Foundation
import SwiftLintCLIBackend
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import Testing

nonisolated private let isSwiftLintInstalled = [
    "/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint", "/usr/bin/swiftlint",
].contains { FileManager.default.fileExists(atPath: $0) }

@MainActor
struct YAMLTaggedValueTests {
    /// What SwiftLint makes of `yaml`, which has `rule` in it, with the types of the values.
    private func asSwiftLintReads(_ yaml: String) throws -> String {
        func typed(_ value: Any) -> String {
            switch value {
            case let block as [String: Any]:
                let entries = block.sorted { $0.key < $1.key }.map { "\($0.key): \(typed($0.value))" }
                return "{" + entries.joined(separator: ", ") + "}"

            case let set as Set<String>:
                return "set \(set.sorted())"

            case let list as [Any]:
                return "[" + list.map(typed).joined(separator: ", ") + "]"

            case let data as Data:
                return "data \(Array(data))"

            default:
                return "\(type(of: value)) \(value)"
            }
        }
        return typed(try #require(try ConfigurationYAML.load(yaml)))
    }

    nonisolated static let values = [
        "!!set {ab, cd}", "!!set {}", "[!!set {ab}]", "!!omap [{ab: 1}]", "!!pairs [{ab: 1}, {ab: 2}]", "!!binary YWI=",
        "!!omap []", "!!pairs []", "!!binary 'YW Jj'", "!!binary \"[YWI=\"",
        "!!binary \"#YWI=\"", "!!binary ''", "[!!binary YWI=, ab]", "!!binary '?'",
        "{nested: !!set {ab}, other: !!binary YWI=}", "!!omap [{ab: !!binary YWI=}, {cd: !!str 5}]", "!!omap [ab]",
    ]

    @Test("a value keeps its tag when the file is written out", arguments: values, [
        "identifier_name: {excluded: <value>}\n", "identifier_name: <value>\n",
        "custom_rules: {mine: {regex: <value>}}\n",
    ])
    func keepsTags(value: String, place: String) throws {
        let yaml = place.replacingOccurrences(of: "<value>", with: value)
        let written = try YAMLConfigurationEngine.serialize(YAMLConfigurationEngine.parse(yaml))

        #expect(try asSwiftLintReads(written) == asSwiftLintReads(yaml))
    }

    @Test("a set is a list where SwiftLint wants one, and becomes one in the file when it changes", arguments: [
        "included", "excluded", "disabled_rules", "opt_in_rules", "analyzer_rules", "only_rules",
        "enabled_rules",
    ])
    func readsSetsAsLists(key: String) throws {
        let config = try YAMLConfigurationEngine.parse("\(key): !!set {todo, nesting}\n")
        let name = key == "enabled_rules" ? "opt_in_rules" : key
        var changed = config
        changed.disabledRules?.append("line_length")
        changed.optInRules?.append("line_length")
        changed.analyzerRules?.append("line_length")
        changed.onlyRules?.append("line_length")
        changed.included?.append("line_length")
        changed.excluded?.append("line_length")

        let written = try YAMLConfigurationEngine.serialize(config)
        #expect(try asSwiftLintReads(written) == "{\(name): set [\"nesting\", \"todo\"]}")
        #expect(
            try YAMLConfigurationEngine.serialize(changed) == "\(name):\n  - todo\n  - nesting\n  - line_length\n"
        )
    }

    @Test("changing another option of the rule keeps the set")
    func keepsSetOnSave() throws {
        let yaml = "identifier_name:\n  excluded: !!set {ab, cd}\n  min_length: 4\n"
        var config = try YAMLConfigurationEngine.parse(yaml)
        config.rules["identifier_name"]?.parameters?["min_length"] = AnyCodable(5)
        let saved = try YAMLConfigurationEngine.serialize(config, preservingLayoutOf: yaml)

        #expect(try asSwiftLintReads(saved) == "{identifier_name: {excluded: set [\"ab\", \"cd\"], min_length: Int 5}}")
    }

    @Test("a save leaves the lines of a value alone that it doesn't change", arguments: [
        "!!binary |\n    YWJj\n    ZGVm\n", "!!binary 'YW Jj'\n", "!!set {ab, cd}\n", "!!omap []\n",
        "!!omap [{ab: !!binary YWI=}, {cd: [!!str 5]}]\n",
        // A text that reads like the tag, or like what stands for it.
        "'!!binary YWI='\n", "binary-YWI=\n",
    ], ["identifier_name:\n  # Why\n  min_length: 4\n  excluded: ", "custom_rules:\n # Why\n mine:\n  regex: "])
    func keepsLayout(value: String, section: String) throws {
        let yaml = section + value
        var config = try YAMLConfigurationEngine.parse(yaml)
        config.disabledRules = ["todo"]

        let saved = try YAMLConfigurationEngine.serialize(config, preservingLayoutOf: yaml)
        #expect(saved == yaml + "disabled_rules:\n  - todo\n")
    }

    @Test("a save leaves a set of paths, and what uses its anchor, as they were")
    func keepsAnchoredSets() throws {
        let yaml = "excluded: &paths !!set {Pods, Tests}\nincluded: *paths\n"
            + "identifier_name:\n  # Why\n  excluded: *paths\n"
        var config = try YAMLConfigurationEngine.parse(yaml)
        #expect(config.excluded == ["Pods", "Tests"])
        config.disabledRules = ["todo"]

        let saved = try YAMLConfigurationEngine.serialize(config, preservingLayoutOf: yaml)
        #expect(saved == yaml + "disabled_rules:\n  - todo\n")
    }

    @Test("two values are the same only with the same tag and contents")
    func comparesTags() throws {
        func value(_ yaml: String) -> Any? { LayoutPreservingEdit.load(yaml) }

        #expect(LayoutPreservingEdit.sameValue(value("a: !!set {b}"), value("a: !!set\n  ? b")))
        #expect(LayoutPreservingEdit.sameValue(value("a: !!set {b, c}"), value("a: !!set {c, b: ~}")))
        #expect(!LayoutPreservingEdit.sameValue(value("a: !!set {b}"), value("a: !!set {c}")))
        #expect(!LayoutPreservingEdit.sameValue(value("a: !!omap [{b: 5}]"), value("a: !!omap [{b: '5'}]")))
        #expect(!LayoutPreservingEdit.sameValue(value("a: !!set {b}"), value("a: {b: ~}")))
        #expect(!LayoutPreservingEdit.sameValue(value("a: !!binary YWI="), value("a: YWI=")))
    }

    @Test("the editor shows a set as the list SwiftLint makes of it")
    func editsSetAsList() throws {
        let config = try YAMLConfigurationEngine.parse("identifier_name: {excluded: !!set {ab, cd}}\n")
        let excluded = RuleParameter(name: "excluded", type: .array, defaultValue: AnyCodable([String]()))
        var form = RuleParameterValues(readFrom: config.rules["identifier_name"])

        #expect(form.arrayValue(for: excluded) == ["ab", "cd"])
        form.addEntry("ef", to: excluded)
        #expect(form.values["excluded"] == AnyCodable(["ab", "cd", "ef"]))
    }

    @Test("no entry goes into a list with a value that SwiftLint can't read there", arguments: [
        "!!omap [{ab: 1}]", "!!binary YWI=", "[!!set {ab}]", "[ab, !!binary YWI=]",
    ])
    func offersNoEntryBesideTaggedValues(value: String) throws {
        let config = try YAMLConfigurationEngine.parse("identifier_name: {excluded: \(value)}\n")
        let form = RuleParameterValues(readFrom: config.rules["identifier_name"])
        let excluded = RuleParameter(name: "excluded", type: .array, defaultValue: AnyCodable([String]()))

        #expect(!form.canAddEntry("ef", to: excluded))
    }

    @Test("an entry added to a list with defaults leaves such a value as it is")
    func keepsTaggedEntries() throws {
        let config = try YAMLConfigurationEngine.parse("identifier_name: {excluded: [!!binary YWI=]}\n")
        let excluded = RuleParameter(name: "excluded", type: .array, defaultValue: AnyCodable(["id"]))
        var form = RuleParameterValues(readFrom: config.rules["identifier_name"])
        form.addEntry("ef", to: excluded)
        var changed = config
        changed.rules["identifier_name"]?.parameters = form.values

        #expect(
            try asSwiftLintReads(YAMLConfigurationEngine.serialize(changed))
                == "{identifier_name: {excluded: [data [97, 98], String ef]}}"
        )
    }

    @Test("a value can be written as JSON, as it reads")
    func encodes() throws {
        let value = try #require((LayoutPreservingEdit.load("a: !!set {b, c}") as? [String: Any])?["a"])

        #expect(try JSONEncoder().encode(AnyCodable(value)) == Data("\"!!set {b, c}\"".utf8))
    }

    @Test("a custom rule can't run with a `!!binary` for its regex")
    func rejectsBinaryRegex() throws {
        let rules = "custom_rules: {mine: {regex: !!binary YWJj}, two: {regex: ab}}\n"

        #expect(try YAMLConfigurationEngine.parse(rules).usableCustomRuleIds == ["two"])
    }

    @Test("the order of a set's entries is no change to show")
    func ignoresOrderOfSets() throws {
        func config(_ set: String) throws -> YAMLConfigurationEngine.YAMLConfig {
            try YAMLConfigurationEngine.parse(
                "identifier_name: {excluded: \(set)}\ncustom_rules: {mine: {regex: a, match_kinds: \(set)}}\n"
            )
        }
        let diff = try YAMLConfigurationEngine.diff(
            from: config("!!set {comment, string}"),
            to: config("!!set {string, comment}")
        )

        #expect(diff.changes?.isEmpty == true)
        #expect(diff.modifiedRules.isEmpty)
    }

    @Test("the editor knows the access levels in a set under `error`, and writes none twice")
    func readsAccessLevels() throws {
        let config = try YAMLConfigurationEngine.parse("missing_docs: {error: !!set {open}}\n")
        let warning = RuleParameter(name: "warning", type: .array, defaultValue: AnyCodable(["open", "public"]))
        var form = RuleParameterValues(readFrom: config.rules["missing_docs"])
        #expect(form.arrayValue(for: warning).isEmpty)

        form.addEntry("internal", to: warning)
        form.addEntry("open", to: warning)
        #expect(form.overrides(of: [warning])["warning"] == AnyCodable(["internal"]))
    }

    @Test("access levels in two sets can't be the same")
    func rejectsAccessLevelInTwoSets() throws {
        let twice = "missing_docs: {warning: !!set {open}, error: !!set {open}}\n"
        let once = "missing_docs: {warning: !!set {public}, error: !!set {open}}\n"

        #expect(try YAMLConfigurationEngine.parse(twice).rulesWithInvalidSettings == ["missing_docs"])
        #expect(try YAMLConfigurationEngine.parse(once).rulesWithInvalidSettings.isEmpty)
    }

    @Test("for `file_name`, an `!!omap` without blocks is an empty list, and other values with a tag are none")
    func rejectsTaggedValues() throws {
        func rejected(_ value: String) throws -> [String] {
            try YAMLConfigurationEngine.parse("file_name: {excluded: \(value)}\n").rulesWithInvalidSettings.sorted()
        }

        #expect(try rejected("!!omap []").isEmpty)
        #expect(try rejected("!!pairs []").isEmpty)
        #expect(try rejected("!!omap [ab.swift]").isEmpty)
        #expect(try rejected("!!omap [{ab.swift: 1}]") == ["file_name"])
        #expect(try rejected("!!set {ab}") == ["file_name"])
        #expect(try rejected("!!binary YWI=") == ["file_name"])
    }

    @Test("sets of rules can clash, as lists do")
    func findsClashingSets() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "Sets-\(UUID().uuidString).yml")
        defer { try? FileManager.default.removeItem(at: file) }
        let yaml = "only_rules: !!set {todo}\ndisabled_rules: !!set {todo}\nexcluded: !!set {Pods}\n"
        try yaml.write(to: file, atomically: true, encoding: .utf8)
        let keys = try #require(RawConfigKeys.read(file))

        #expect(keys.hasOnlyRulesConflict)
        #expect(keys.isExact)
        #expect(keys.excluded == ["Pods"])
    }

    /// The configs of a workspace, and the files where SwiftLint finds violations of `identifier_name`. Each file
    /// has `let ab = 1`.
    nonisolated struct Setup: Sendable, CustomTestStringConvertible {
        let root: String
        var folder: String?
        let violations: [String]

        var testDescription: String { root + (folder.map { "in Sources: \($0)" } ?? "") }
    }

    nonisolated static let setups = [
        Setup(root: "identifier_name: {excluded: !!set {ab}}\n", violations: []),
        Setup(
            root: "identifier_name: {min_length: 7}\n",
            folder: "identifier_name: {excluded: !!set {ab}}\n",
            violations: ["B.swift"]
        ),
        Setup(root: "excluded: !!set {Sources}\n", violations: ["B.swift"]),
        Setup(root: "included: !!set {Sources}\n", violations: ["A.swift"]),
        // `C.swift` is outside the workspace.
        Setup(root: "included: !!set {../out, Sources}\n", violations: ["A.swift", "C.swift"]),
        Setup(root: "todo: error\n", folder: "disabled_rules: !!set {identifier_name}\n", violations: ["B.swift"]),
        // `!!binary YWI=` is no text, so SwiftLint reads no list in it.
        Setup(root: "identifier_name: {allowed_symbols: !!binary YWI=}\n", violations: ["A.swift", "B.swift"]),
        // SwiftLint takes no set for the block of settings, and goes by the root config's.
        Setup(
            root: "identifier_name: {excluded: [ab]}\n",
            folder: "identifier_name: !!set {excluded}\n",
            violations: []
        ),
    ]

    @Test("the audit counts what SwiftLint reports", .enabled(if: isSwiftLintInstalled), arguments: setups)
    func countsAsSwiftLintDoes(setup: Setup) async throws {
        let folders = try AuditedFolders(.neitherInPrivate)
        defer { folders.remove() }
        try folders.write(["ws/.swiftlint.yml": setup.root])
        if let folder = setup.folder { try folders.write(["ws/Sources/.swiftlint.yml": folder]) }
        try folders.write(["ws/Sources/A.swift": "let ab = 1\n", "ws/B.swift": "let ab = 1\n"])
        try folders.write(["out/C.swift": "let ab = 1\n"])

        #expect(try await folders.simulate("identifier_name").sorted() == setup.violations)
    }
}
