//
//  YAMLConfigEndCommentTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Comments at the end of a section that are further in, such as a rule that is commented out: a save that changes the
//  section keeps them and the others in it, each once (#346).
//

@testable import SwiftLintRuleStudioCore
import Testing

struct YAMLConfigEndCommentTests {
    private func edited(
        _ yaml: String,
        _ change: (inout YAMLConfigurationEngine.YAMLConfig) -> Void
    ) throws -> String {
        var config = try YAMLConfigurationEngine.parse(yaml)
        change(&config)
        return try YAMLConfigurationEngine.serialize(config, preservingLayoutOf: yaml)
    }

    nonisolated static let ends = [
        "  # - nesting\n", "  # - nesting\n\n", "      # - nesting\n # - file_name\n",
        "  # - nesting\n\n  # - file_name\n",
        "# At the edge\n  # - nesting\n", "\n  # - nesting\n# At the edge\n\n",
    ]
    nonisolated static let following = ["", "reporter: json\n", "# About it\nreporter: json\n", "'reporter': json\n"]

    @Test("a list keeps its comments when it changes", arguments: ends, following)
    func keepsCommentsInList(end: String, next: String) throws {
        let items = "disabled_rules:\n  - todo # why\n  # noisy\n  - line_length\n"

        #expect(
            try edited(items + end + next) { $0.disabledRules?.append("force_cast") }
                == items + "  - force_cast\n" + end + next
        )
        #expect(
            try edited(items + end + next) { $0.disabledRules = ["todo"] }
                == "disabled_rules:\n  - todo # why\n" + end + next
        )
    }

    @Test("a rule's settings keep their comments when one changes", arguments: ends, following)
    func keepsCommentsInSettings(end: String, next: String) throws {
        func yaml(_ warning: Int) -> String {
            "line_length:\n  # Agreed\n  warning: \(warning)\n  # Never\n  error: 200\n" + end + next
        }

        #expect(
            try edited(yaml(120)) { $0.rules["line_length"]?.parameters?["warning"] = AnyCodable(140) } == yaml(140)
        )
    }

    @Test("a section that is written out again keeps the comments at its end", arguments: following)
    func keepsCommentsOfRewrittenSection(next: String) throws {
        let end = "  # - nesting\n\n  # - file_name\n"

        #expect(
            try edited("disabled_rules: [todo, nesting]\n" + end + next) { $0.disabledRules = ["todo"] }
                == "disabled_rules:\n  - todo\n" + end + next
        )
    }

    @Test("a comment at the end of a section that is written out again stays out of the text above it")
    func keepsCommentOutOfText() throws {
        func rule(_ regex: String, end: String) -> String {
            "custom_rules:\n  mine:\n    regex: |\n      \(regex)\n      # bar\n" + end + "todo: error\n"
        }
        let imported = try YAMLConfigurationEngine.parse(rule("new", end: ""))
        let current = rule("old", end: "    # note\n        # deep\n")

        #expect(
            try YAMLConfigurationEngine.serialize(imported, preservingLayoutOf: current)
                == rule("new", end: "    # note\n    # deep\n")
        )
    }

    @Test("a list that takes the place of another doesn't get the comments in it")
    func leavesCommentsOfOtherList() throws {
        let yaml = "disabled_rules:\n  - empty_count\n  # - nesting\nreporter: json\n"

        #expect(
            try edited(yaml) {
                $0.disabledRules = nil
                $0.optInRules = ["empty_count"]
            } == "reporter: json\nopt_in_rules:\n  - empty_count\n"
        )
    }

    @Test("a file with a text that ends in blank lines is edited in place")
    func keepsTextThatEndsInBlankLines() throws {
        let rule = "custom_rules:\n  mine: # ours\n    regex: |+\n      foo\n\n"
        let yaml = rule + "disabled_rules:\n  - todo # why\n"

        #expect(try edited(yaml) { $0.disabledRules?.append("nesting") } == yaml + "  - nesting\n")
    }

    @Test("a comment at the end of a section goes with it")
    func removesCommentWithSection() throws {
        let yaml = "todo: error\ndisabled_rules:\n  - nesting\n  # - file_name\n# About it\nreporter: json\n"

        #expect(try edited(yaml) { $0.disabledRules = nil } == "todo: error\n# About it\nreporter: json\n")
    }

    @Test("a repair of the rule lists keeps the comment of a list below which there is one further in")
    func keepsCommentsInRepair() throws {
        let yaml = """
            # Agreed
            only_rules:
              - force_cast
              # - nesting
            # Worth trying
            opt_in_rules:
              - empty_count
              # - file_name
            reporter: json

            """
        let repaired = try YAMLConfigurationEngine.parse(yaml).normalizedRuleLists()

        #expect(try YAMLConfigurationEngine.serialize(repaired, preservingLayoutOf: yaml) == """
            # Agreed
            # Worth trying
            only_rules:
              - force_cast
              - empty_count
              # - nesting
            reporter: json

            """)
    }

    @Test("a rule's new name takes the comments directly above it along, and leaves the others", arguments: [
        ("", "# About it\n"), ("# Apart\n\n", "# About it\n# and why\n"),
        ("# Apart\n\n", ""), ("# About it\n\n", "# About it\n"),
        ("notes: |-\n  text\n # Below\n", ""),
        ("notes: |-\n  text\n  # text\n # Below\n", "# About it\n"),
        ("disabled_rules:\n  - todo\n  # - nesting\n# Apart\n  # - file_name\n", "# About it\n"),
    ])
    func movesCommentsWithRenamedRule(before: String, above: String) throws {
        // The comments among the settings and below them go along, too.
        let rule = "    # Short\n    min_length: 2 # or 3\n    excluded: [x]\n    # max_length: 40\n"

        #expect(
            try edited(before + above + "variable_name: # ours\n" + rule + "reporter: json\n") {
                $0.renameRule("variable_name", to: "identifier_name")
            } == before + "reporter: json\n" + above + "identifier_name: # ours\n" + rule
        )
    }

    private func migrated(_ yaml: String) throws -> String {
        let assistant = MigrationAssistant()
        return try edited(yaml) { config in
            let plan = assistant.detectMigrations(config: config, fromVersion: "0.40.0", toVersion: "0.65.1")
            assistant.applyMigration(plan, to: &config)
        }
    }

    @Test("a renamed rule keeps its own comments beside a removed one with equal settings", arguments: [
        " error # until June\n", "\n  # until June\n  severity: error\n  # severity: warning\n",
    ])
    func keepsCommentsApartInMigration(removed: String) throws {
        let own = "\n  # agreed\n  severity: error\n  # never\n"

        #expect(
            try migrated("# Hides a bug\ninert_defer:\(removed)# Ours\nvariable_name:\(own)reporter: json\n")
                == "reporter: json\n# Ours\nidentifier_name:\(own)"
        )
        // The same comment above both, one of them set apart.
        #expect(
            try migrated("# Agreed\n\ninert_defer:\(removed)# Agreed\nvariable_name:\(own)reporter: json\n")
                == "# Agreed\n\nreporter: json\n# Agreed\nidentifier_name:\(own)"
        )
    }

    @Test("two renamed rules with equal settings each keep their own comments, one of them an alias")
    func keepsCommentsOfEachRenamedRule() throws {
        let yaml = """
            todo: &sev warning
            variable_name: *sev # names
            if_let_shadowing: warning # shadows
            reporter: json

            """

        #expect(try migrated(yaml) == """
            todo: &sev warning
            reporter: json
            identifier_name: *sev # names
            shorthand_optional_binding: warning # shadows

            """)
    }

    @Test("a rule that is renamed and changed in one save keeps its comments")
    func keepsCommentsOfRenamedAndChangedRule() throws {
        let yaml = "variable_name:\n  # short\n  min_length: 2\n  # end\ntodo: error\n"

        #expect(
            try edited(yaml) {
                $0.renameRule("variable_name", to: "identifier_name")
                $0.rules["identifier_name"]?.parameters?["max_length"] = AnyCodable(50)
            } == "todo: error\nidentifier_name:\n  # short\n  min_length: 2\n  max_length: 50\n  # end\n"
        )
    }

    @Test("an option that takes the place of another doesn't get its comment")
    func leavesCommentsOfOtherOption() throws {
        let yaml = "lenient: true # until the clean-up is done\nreporter: json\n"
        let imported = try YAMLConfigurationEngine.parse("strict: true\nreporter: json\n")

        #expect(
            try YAMLConfigurationEngine.serialize(imported, preservingLayoutOf: yaml)
                == "reporter: json\nstrict: true\n"
        )
    }

    @Test("enabled_rules keeps its comments under its new name", arguments: ["", "reporter: json\n"])
    func keepsCommentsOfEnabledRules(next: String) throws {
        let items = "\n  - empty_count # why\n  # noisy\n  - file_name\n"
        let end = "  # - explicit_init\n"

        #expect(try edited("enabled_rules:" + items + end + next) { _ in } == next + "opt_in_rules:" + items + end)
        #expect(
            try edited("enabled_rules:" + items + end + next) { $0.optInRules?.append("nesting") }
                == next + "opt_in_rules:" + items + "  - nesting\n" + end
        )
    }

    @Test("a comment that is apart from enabled_rules, or about the section above it, isn't written twice", arguments: [
        "# Top\n\n", "disabled_rules:\n  - todo\n  # - nesting\n",
    ])
    func leavesCommentsAboveEnabledRules(before: String) throws {
        let items = "\n  - empty_count\n"

        #expect(
            try edited(before + "# Ours\nenabled_rules:" + items + "reporter: json\n") { _ in }
                == before + "reporter: json\n# Ours\nopt_in_rules:" + items
        )
    }
}
