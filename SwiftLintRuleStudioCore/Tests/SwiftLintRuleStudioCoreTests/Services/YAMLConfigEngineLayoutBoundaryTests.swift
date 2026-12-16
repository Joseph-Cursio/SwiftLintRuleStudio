//
//  YAMLConfigEngineLayoutBoundaryTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Where editing a file in place stops: what it refuses to edit, and the lines inside a
//  section it has to step over or read through.
//

@testable import SwiftLintRuleStudioCore
import Testing

struct YAMLConfigEngineLayoutBoundaryTests {
    private func edited(
        _ yaml: String,
        _ change: (inout YAMLConfigurationEngine.YAMLConfig) -> Void
    ) throws -> String {
        var config = try YAMLConfigurationEngine.parse(yaml)
        change(&config)
        return try YAMLConfigurationEngine.serialize(config, preservingLayoutOf: yaml)
    }

    @Test("A second document, a document end or a tab-indented line after the first key isn't edited in place",
          arguments: [
              "disabled_rules:\n  - todo\n---\nopt_in_rules:\n  - empty_count\n",
              "disabled_rules:\n  - todo\n...\n",
              "disabled_rules:\n  - todo\n\topt_in_rules: [empty_count]\n",
          ])
    func refusesWhatIsNotOneBlockMapping(existing: String) {
        let regenerated = "disabled_rules:\n  - todo\nopt_in_rules:\n  - empty_count\n"

        #expect(LayoutPreservingEdit.text(editing: existing, toMatch: regenerated) == nil)
    }

    @Test("A comment among a rule's settings stays when one of them changes")
    func commentAmongSettings() throws {
        let yaml = "line_length:\n  # house style\n  warning: 160\n  error: 200\n"

        let result = try edited(yaml) {
            $0.rules["line_length"]?.parameters?["warning"] = AnyCodable(120)
        }

        #expect(result == "line_length:\n  # house style\n  warning: 120\n  error: 200\n")
    }

    @Test("A quoted top-level key is matched by its name, keeping its quotes and its place")
    func quotedKeys() throws {
        let yaml = "\"disabled_rules\":\n  - todo\n'line_length': 120\n"

        let result = try edited(yaml) { $0.disabledRules = ["todo", "force_cast"] }

        #expect(result == "\"disabled_rules\":\n  - todo\n  - force_cast\n'line_length': 120\n")
    }

    @Test("The first section goes below what a file with nothing in it has", arguments: [
        ("# Agreed with the team\n", "# Agreed with the team\n\n"),
        ("# Agreed with the team\n\n", "# Agreed with the team\n\n"),
        ("# One\n\n# Two\n", "# One\n\n# Two\n\n"),
        ("  # Indented\n", "  # Indented\n\n"),
        ("---\n", "---\n"),
        ("---\n# Agreed with the team\n", "---\n# Agreed with the team\n\n"),
        ("", ""),
    ])
    func firstSection(yaml: String, opening: String) throws {
        let result = try edited(yaml) { $0.optInRules = ["empty_count"] }

        #expect(result == opening + "opt_in_rules:\n  - empty_count\n")
    }

    // MARK: - Comments of a section that goes

    @Test("A repair keeps the comments of the lists it drops, in the order its preview shows")
    func repairKeepsDroppedListsComments() throws {
        let yaml = """
            # Too noisy
            disabled_rules:
              - line_length
            # The rules we agreed on
            only_rules:
              - force_cast
            # Worth trying
            # for a month
            opt_in_rules:
              - empty_count

            """
        let repaired = try YAMLConfigurationEngine.parse(yaml).normalizedRuleLists()
        let saved = try YAMLConfigurationEngine.serialize(repaired, preservingLayoutOf: yaml)

        #expect(saved == """
            # The rules we agreed on
            # Worth trying
            # for a month
            # Too noisy
            only_rules:
              - force_cast
              - empty_count

            """)
        #expect(try saved == YAMLConfigurationEngine.serialize(repaired))
    }

    @Test("A renamed rule's comment joins its new name's where both have settings")
    func renameKeepsBothComments() throws {
        let yaml = """
            # Old limits
            variable_name:
              severity: error
            # New limits
            identifier_name:
              min_length: 3

            """
        var config = try YAMLConfigurationEngine.parse(yaml)
        config.renameRule("variable_name", to: "identifier_name")

        let saved = try YAMLConfigurationEngine.serialize(config, preservingLayoutOf: yaml)

        #expect(saved == """
            # New limits
            # Old limits
            identifier_name:
              min_length: 3
              severity: error

            """)
    }

    @Test("A removed section takes its own comment with it, even where another section's reads the same")
    func removedSectionTakesItsComment() throws {
        let yaml = "# TODO\nexcluded:\n  - Pods\n# TODO\nopt_in_rules:\n  - empty_count\n"
        var config = try YAMLConfigurationEngine.parse(yaml)
        config.optInRules = nil

        let saved = try YAMLConfigurationEngine.serialize(config, preservingLayoutOf: yaml)

        #expect(saved == "# TODO\nexcluded:\n  - Pods\n")
    }

    @Test("When the last section goes, the comments that aren't about it stay", arguments: [
        ("# Team\n\nopt_in_rules:\n  - empty_count\n", "# Team\n"),
        ("# One\n\n# Two\n\n# About the list\nopt_in_rules:\n  - empty_count\n", "# One\n\n# Two\n"),
        ("opt_in_rules:\n  - empty_count\n\n# For later\n", "# For later\n"),
        ("---\n# Team\n\nopt_in_rules:\n  - empty_count\n", "---\n# Team\n"),
        ("---\nopt_in_rules:\n  - empty_count\n", "---\n"),
        // Nothing is left, so it's written as an empty mapping.
        ("# About the list\nopt_in_rules:\n  - empty_count\n", "{}\n"),
        ("\nopt_in_rules:\n  - empty_count\n", "{}\n"),
    ])
    func lastSectionGoes(yaml: String, expected: String) throws {
        let result = try edited(yaml) { $0.optInRules = nil }

        #expect(result == expected)
        #expect(try YAMLConfigurationEngine.parse(result) == YAMLConfigurationEngine.YAMLConfig())
    }

    @Test("A file with nothing but comments is saved as it was when nothing is added")
    func unchangedCommentsOnlyFile() throws {
        let yaml = "# One\n\n  # Two\n\n"

        #expect(try edited(yaml) { _ in } == yaml)
    }

    @Test("A comment standing on its own below a removed section stays", arguments: [
        // Between two sections, at the top of the file, and at its end.
        (
            "excluded:\n  - Pods\n\nopt_in_rules:\n  - todo\n\n# -- Settings --\n\nline_length: 120\n",
            "excluded:\n  - Pods\n\n# -- Settings --\n\nline_length: 120\n"
        ),
        (
            "excluded:\n  - Pods\nopt_in_rules:\n  - todo\n\n# -- Settings --\n\nline_length: 120\n",
            "excluded:\n  - Pods\n\n# -- Settings --\n\nline_length: 120\n"
        ),
        (
            "opt_in_rules:\n  - todo\n\n# -- Settings --\n\nline_length: 120\n",
            "# -- Settings --\n\nline_length: 120\n"
        ),
        (
            "line_length: 120\n\nopt_in_rules:\n  - todo\n\n# See the wiki\n",
            "line_length: 120\n\n# See the wiki\n"
        ),
    ])
    func standaloneCommentStays(yaml: String, expected: String) throws {
        var config = try YAMLConfigurationEngine.parse(yaml)
        config.optInRules = nil

        #expect(try YAMLConfigurationEngine.serialize(config, preservingLayoutOf: yaml) == expected)
    }
}
