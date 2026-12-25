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
}
