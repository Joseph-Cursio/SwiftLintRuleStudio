//
//  YAMLConfigTextWithHashTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Comments beside a text of several lines, such as a custom rule's regex, and lines of one that start with `#`: a
//  save keeps them apart (#340).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct YAMLConfigTextWithHashTests {
    /// `yaml` with `empty_count` turned on, as `writer` writes it.
    private func saved(_ yaml: String, by writer: ConfigWriter) throws -> String {
        let configFile = try YAMLConfigurationEngineTestHelpers.createTempConfigFile(content: yaml)
        defer { YAMLConfigurationEngineTestHelpers.cleanupTempFile(configFile) }
        var config = try YAMLConfigurationEngine.loadConfig(at: configFile)
        config.enableRule("empty_count", kind: .optIn)
        return try writer.text(of: config, over: configFile)
    }

    private func value(of key: String, in yaml: String) -> Any? {
        (LayoutPreservingEdit.load(yaml) as? [String: Any])?[key]
    }

    nonisolated static let regexes = [
        // A comment below the text, in a file indented by four.
        "    no_foo:\n        regex: |-\n            foo\\ as\n        # see the guide\n",
        "    no_foo:\n        regex: >\n            foo\\ as\n\n        # see\n\n        # the guide\n",
        "    no_foo:\n        regex: |+\n            foo\n\n        # see the guide\n",
        "    no_foo:\n        included:\n            - |-\n                foo\n            # see the guide\n",
        // Lines of the text.
        "  no_foo:\n    regex: |-\n      foo\n      # bar\n",
        "  no_foo:\n    regex: |- # two lines\n      # foo\n      bar\n",
        "  no_foo:\n    regex: \"foo\n      # bar\"\n",
        "  no_foo:\n    regex: 'foo\n      # bar\n      baz'\n",
        "  no_foo:\n    included:\n      - |-\n        foo\n        # bar\n",
        // Also with a character for private use, which tells the lines apart, already there.
        "  no_foo:\n    regex: |-\n      [\u{E000}-\u{F8FF}]\n      # bar\n",
        // Both.
        "    no_foo:\n        regex: |-\n            foo\n            # bar\n        # see the guide\n",
        // A line of the text that reads like the key the comment is above.
        "  no_foo:\n    regex: |-\n      foo\n      todo: bar\n    # see the guide\n",
    ]

    @Test("a save keeps a text of several lines beside comments", arguments: regexes, ConfigWriter.allCases)
    func keepsTexts(rule: String, writer: ConfigWriter) throws {
        let yaml = "custom_rules:\n\(rule)# Later\ntodo: error\n"
        let written = try saved(yaml, by: writer)

        let rules = value(of: "custom_rules", in: written)

        #expect(LayoutPreservingEdit.sameValue(rules, value(of: "custom_rules", in: yaml)))
        #expect(written.contains("# Later\ntodo: error\n") || written.contains("# Later\ntodo:\n  severity: error\n"))
        for text in ["see the guide", "# bar"] {
            #expect(written.ranges(of: text).count == yaml.ranges(of: text).count)
        }
    }

    @Test("a comment below a text indented anew goes no deeper than the text's key")
    func placesCommentBelowText() throws {
        let rule = "    no_foo:\n        regex: |-\n            foo\n        # see the guide\n"
        let yaml = "custom_rules:\n\(rule)todo: error\n"
        let config = try YAMLConfigurationEngine.parse(yaml)

        #expect(try YAMLConfigurationEngine.serialize(config).hasPrefix(
            "custom_rules:\n  no_foo:\n    regex: |-\n      foo\n    # see the guide\ntodo:"
        ))
    }

    @Test("a comment goes above its top-level key, not a key of that name in a rule's settings")
    func placesCommentAboveTopLevelKey() throws {
        let yaml = "custom_rules:\n  no_foo:\n    regex: foo\n    excluded: Tests\n# Not ours\nexcluded: [Pods]\n"
        let config = try YAMLConfigurationEngine.parse(yaml)

        #expect(try YAMLConfigurationEngine.serialize(config).contains("\n# Not ours\nexcluded:\n  - Pods\n"))
    }

    @Test("a comment above a key in a rule's settings doesn't go above a top-level key of that name")
    func leavesOutCommentsInSettings() throws {
        let yaml = "identifier_name:\n  # Coordinates\n  excluded: [x, y]\n# Not ours\nexcluded: [Pods]\n"
        let config = try YAMLConfigurationEngine.parse(yaml)

        #expect(config.comments == ["excluded": "# Not ours"])
    }

    @Test("a number in the file, also after a `#` in a text, is no line's")
    func readsNumbersAsValues() throws {
        let rule = "custom_rules:\n  no_foo:\n    regex: |-\n      #7\n"
        let config = try YAMLConfigurationEngine.parse(rule + "# Long\nline_length: 4\n\n# Later\ntodo: error\n")

        #expect(config.comments == ["line_length": "# Long", "todo": "# Later"])
    }

    @Test("comments stay above the top-level keys of a file that has them further in", arguments: [
        "  # Long\n  line_length: 120\n  # Later\n\n  # Much later\n  todo: error\n",
        "{\n  # Long\n  line_length: 120,\n  # Later\n\n  # Much later\n  \"todo\": error\n}\n",
        "{ \"line_length\": 120,\n\t# Later\n\t# Much later\ntodo: error}\n",
        "'line_length': 120\n# Later\n# Much later\n'todo': error\n",
    ], ConfigWriter.allCases)
    func keepsCommentsOfIndentedKeys(yaml: String, writer: ConfigWriter) throws {
        let written = try saved(yaml, by: writer)

        #expect(value(of: "opt_in_rules", in: written) as? [String] == ["empty_count"])
        #expect(written.ranges(of: "# Long").count == yaml.ranges(of: "# Long").count)
        let lines = written.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        let last = try #require(lines.firstIndex(of: "# Much later"))
        #expect(lines[last - 1] == "# Later")
        #expect(lines[last + 1].contains("todo"))
    }

    @Test("a comment above a key that a merge key brings in goes above no top-level key")
    func leavesOutCommentsOfMergedKeys() throws {
        let yaml = "custom_rules: &rules\n  # Ours\n  no_foo: {regex: foo}\n<<: *rules\n# Later\ntodo: error\n"

        #expect(try YAMLConfigurationEngine.parse(yaml).comments == ["todo": "# Later"])
    }

    @Test("an indented comment isn't written twice beside a key in quotes", arguments: ["'reporter'", "\"reporter\""])
    func keepsIndentedCommentOnce(key: String) throws {
        let yaml = "identifier_name:\n    min_length: 2\n    # note\n\(key): xcode\n"

        #expect(try saved(yaml, by: .save) == yaml + "opt_in_rules:\n  - empty_count\n")
    }

    @Test("a section that ends with a text of several lines stays as it was", arguments: [
        "|", "|-", ">", "|+", ">+", "|2+",
    ])
    func keepsSectionsThatEndWithText(header: String) throws {
        let rule = "    no_foo:\n        # Why\n        regex: \(header)\n            foo\n            bar\n\n"
        let yaml = "custom_rules:\n\(rule)# Later\ntodo: error\n"

        #expect(try saved(yaml, by: .save) == yaml + "\nopt_in_rules:\n  - empty_count\n")
    }

    @Test("a file that ends with a text after `|+` stays as it was, and gets no `...`", arguments: [
        "|+\n            foo\n", "|+\n            foo\n\n\n", ">+\n            foo\n\n",
        "|+\n            foo\n\n        # see the guide\n",
    ])
    func keepsFilesThatEndWithText(regex: String) throws {
        let yaml = "todo: error # Later\ncustom_rules:\n    no_foo:\n        # Why\n        regex: \(regex)"
        var config = try YAMLConfigurationEngine.parse(yaml)

        #expect(try YAMLConfigurationEngine.serialize(config, preservingLayoutOf: yaml) == yaml)
        let written = try YAMLConfigurationEngine.serialize(config)
        #expect(!written.contains("..."))
        let rules = value(of: "custom_rules", in: written)
        #expect(LayoutPreservingEdit.sameValue(rules, value(of: "custom_rules", in: yaml)))

        config.enableRule("empty_count", kind: .optIn)
        let edited = try YAMLConfigurationEngine.serialize(config, preservingLayoutOf: yaml)
        #expect(edited == yaml + "opt_in_rules:\n  - empty_count\n")
    }
}
