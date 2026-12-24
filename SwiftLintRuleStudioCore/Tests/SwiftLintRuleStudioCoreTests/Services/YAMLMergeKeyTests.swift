//
//  YAMLMergeKeyTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  What a YAML merge key (`<<: *base`) or an alias brings into a rule's settings counts as the rule's own, as it does
//  in SwiftLint, and a save doesn't lose it (#327).
//

@testable import SwiftLintRuleStudioCore
import Testing

struct YAMLMergeKeyTests {
    private typealias Engine = YAMLConfigurationEngine

    private static let shared = "base: &base\n  severity: warning\n"

    /// The file `yaml` is once `change` is saved.
    private func saved(_ yaml: String, _ change: (inout Engine.YAMLConfig) throws -> Void) throws -> String {
        var config = try Engine.parse(yaml)
        try change(&config)
        let text = try Engine.serialize(config, preservingLayoutOf: yaml)
        // What a save writes has to be read as what was saved.
        #expect(try Engine.parse(text).rules == config.rules.filter(\.value.enabled))
        return text
    }

    @Test("a rule has the settings a merge key brings in, its own first", arguments: [
        ("force_cast:\n  <<: *base\n", Severity.warning),
        ("force_cast: *base\n", .warning),
        ("force_cast:\n  <<: *base\n  severity: error\n", .error),
        ("force_cast:\n  severity: error\n  <<: *base\n", .error),
        ("two: &two {severity: error}\nforce_cast:\n  <<: [*base, *two]\n", .warning),
        ("two: &two\n  <<: *base\nforce_cast:\n  <<: *two\n", .warning),
        ("rules_we_share: &rules\n  force_cast: {<<: *base}\n<<: *rules\n", .warning),
    ])
    func settings(yaml: String, severity: Severity) throws {
        let config = try Engine.parse(Self.shared + yaml)
        #expect(config.settings(of: "force_cast") == RuleConfiguration(severity: severity))
        #expect(!config.rulesWithInvalidSettings.contains("force_cast"))
    }

    @Test("it brings in nothing in quotes, or without a mapping", arguments: ["'<<': *base", "<<: 5", "<<: [5]"])
    func bringsInNothing(entry: String) throws {
        let config = try Engine.parse(Self.shared + "force_cast:\n  \(entry)\n")
        #expect(config.settings(of: "force_cast")?.severity == nil)
        #expect(config.rulesWithInvalidSettings.contains("force_cast"))
    }

    @Test("a custom rule's own entry wins when only one of the two names is in quotes")
    func quotedName() throws {
        let config = try Engine.parse(
            "shared: &shared\n  404: {regex: print}\ncustom_rules:\n  '404': {regex: dump}\n  <<: *shared\n"
        )
        #expect(config.customRuleIds == ["404"])
    }

    @Test("a rule keeps what it has from another's settings when those change or go")
    func changedAnchor() throws {
        let yaml = "line_length: &limits\n  warning: 80\n# as long\nfile_length:\n  <<: *limits\n  error: 900\n"
        let rest = "# as long\nfile_length:\n  error: 900\n  warning: 80\n"
        let changed = try saved(yaml) {
            $0.setSettings(RuleConfiguration(parameters: ["warning": AnyCodable(100)]), of: "line_length")
        }
        #expect(changed == "line_length:\n  warning: 100\n" + rest)
        #expect(try saved(yaml) { $0.rules["line_length"] = nil } == rest)
    }

    @Test("rules a merge key brings into the file are written out when one of them changes")
    func changedSharedRule() throws {
        let yaml = "shared: &shared\n  force_cast: warning\n  todo: error\n<<: *shared\n"
        let text = try saved(yaml) { $0.setSettings(RuleConfiguration(severity: .error), of: "force_cast") }
        #expect(!text.contains("<<"))
        let config = try Engine.parse(text)
        #expect(config.settings(of: "force_cast")?.severity == .error)
        #expect(config.settings(of: "todo")?.severity == .error)
    }
}
