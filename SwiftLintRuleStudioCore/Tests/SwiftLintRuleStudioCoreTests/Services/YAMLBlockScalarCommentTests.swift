//
//  YAMLBlockScalarCommentTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Comments near text on lines of its own, such as a custom rule's `regex: |-`: writing the file again puts no comment
//  in the text, and takes no line of the text for a comment.
//

import Foundation
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct YAMLBlockScalarCommentTests {
    private typealias Engine = YAMLConfigurationEngine

    /// `yaml` as `writer` writes it with `empty_count` turned on.
    private func written(_ yaml: String, by writer: ConfigWriter) throws -> String {
        let file = try YAMLConfigurationEngineTestHelpers.createTempConfigFile(content: yaml)
        defer { YAMLConfigurationEngineTestHelpers.cleanupTempFile(file) }
        var config = try Engine.loadConfig(at: file)
        config.optInRules = ["empty_count"]
        return try writer.text(of: config, over: file)
    }

    /// The regex of `no_foo`, as SwiftLint reads it.
    private func regex(in yaml: String) throws -> String? {
        let config = try ConfigurationYAML.load(yaml) as? [String: Any]
        let rules = config?["custom_rules"] as? [String: Any]
        return (rules?["no_foo"] as? [String: Any])?["regex"] as? String
    }

    private func count(_ line: String, in yaml: String) -> Int {
        yaml.components(separatedBy: "\n").count { $0.trimmingCharacters(in: .whitespaces) == line }
    }

    // MARK: - A comment after the text

    /// The first example of issue 340.
    private let fourSpaces = """
    custom_rules:
        no_foo:
            regex: |-
                foo\\ as
            # see the guide
    trailing_whitespace: error

    """

    @Test("A comment after a regex in a file indented by four spaces stays out of the regex")
    func commentAfterRegex() throws {
        #expect(try written(fourSpaces, by: .save) == fourSpaces + "opt_in_rules:\n  - empty_count\n")
        // Written from scratch, it stays level with `regex`.
        #expect(try written(fourSpaces, by: .serialize) == """
        custom_rules:
          no_foo:
            regex: |-
              foo\\ as
            # see the guide
        trailing_whitespace: error
        opt_in_rules:
          - empty_count

        """)
    }

    @Test("Whatever the header of the text, a save changes only what it is about", arguments: [
        "|", "|-", "|+", ">", ">-", ">+", "|2", "|2-", "|2+", "|-2", ">2-", "!!str |-", "&foo |-",
    ])
    func headers(header: String) throws {
        // The blank line is text after `+`, and only there. After a `2` two of the spaces are text.
        let yaml = """
        custom_rules:
            no_foo:
                regex: \(header)
                    foo
                    bar

                # see the guide
                    # and the wiki
        trailing_whitespace: error

        """
        let regex = try #require(try regex(in: yaml))
        #expect(regex.contains("foo") && !regex.contains("#"))

        #expect(try written(yaml, by: .save) == yaml + "opt_in_rules:\n  - empty_count\n")
        let serialized = try written(yaml, by: .serialize)
        #expect(try self.regex(in: serialized) == regex)
        #expect(count("# see the guide", in: serialized) == 1)
        #expect(count("# and the wiki", in: serialized) == 1)
    }

    @Test("Text at the top level or in a list gets no comment either", arguments: [
        "unknown_key: |-\n    foo\n  # note\n",
        "unknown_key:\n    - |-\n        foo\n    # note\n",
        "unknown_key:\n    - - |-\n            foo\n        # note\n",
        "unknown_key:\n    - text: |-\n            foo\n          # note\n",
    ], ConfigWriter.allCases)
    func otherPlaces(section: String, writer: ConfigWriter) throws {
        let yaml = section + "trailing_whitespace: error\n"
        let expected = (LayoutPreservingEdit.load(yaml) as? [String: Any])?["unknown_key"]

        let text = try written(yaml, by: writer)

        #expect(LayoutPreservingEdit.sameValue(
            (LayoutPreservingEdit.load(text) as? [String: Any])?["unknown_key"],
            expected
        ))
        #expect(count("# note", in: text) == 1)
    }

    @Test("A comment stays out of the regex that comes above it once the section between them goes")
    func sectionBetweenGoes() throws {
        let yaml = """
        custom_rules:
          no_foo:
            regex: |-
              foo
        disabled_rules:
          - todo
              # see the guide
        trailing_whitespace: error

        """
        var config = try Engine.parse(yaml)
        config.disabledRules = nil

        let text = try Engine.serialize(config)

        #expect(try regex(in: text) == "foo")
        #expect(count("# see the guide", in: text) == 1)
    }

    @Test("A save keeps a comment after a regex that ends the file", arguments: ["|", "|-", "|+", ">", ">-", "|2-"])
    func commentAtTheEnd(header: String) throws {
        let yaml = """
        custom_rules:
            no_foo:
                regex: \(header)
                    foo
                # see the guide

        """

        #expect(try written(yaml, by: .save) == yaml + "opt_in_rules:\n  - empty_count\n")
        // From scratch only the comments above a top-level key are written.
        #expect(try regex(in: written(yaml, by: .serialize)) == regex(in: yaml))
    }

    // MARK: - Text that looks like a comment

    @Test("A line of the regex that starts with # is written once")
    func hashInRegex() throws {
        // The second example of issue 340.
        let yaml = """
        custom_rules:
          no_foo:
            regex: |-
              foo
              # bar
        trailing_whitespace: error

        """
        #expect(try Engine.parse(yaml).comments.isEmpty)
        for writer in ConfigWriter.allCases {
            #expect(try written(yaml, by: writer) == yaml + "opt_in_rules:\n  - empty_count\n")
        }
    }

    @Test("Lines that start with # are told apart from the comments around them", arguments: [
        // Each has `# bar` in its text, then a comment.
        "|\n            foo\n            # bar\n        # see the guide\n",
        "|2-\n            foo\n          # bar\n        # see the guide\n",
        "|+\n            foo\n            # bar\n\n        # see the guide\n",
        "|-\n            # bar\n            foo\n        # see the guide\n",
        "|-\n\n            # bar\n        # see the guide\n",
        ">-\n            foo\n            # bar\n        # see the guide\n",
        "\"foo\n            # bar\"\n        # see the guide\n",
        "'foo\n            # bar'\n        # see the guide\n",
    ])
    func hashAndComment(regex text: String) throws {
        let yaml = "custom_rules:\n    no_foo:\n        regex: \(text)trailing_whitespace: error\n"
        let regex = try #require(try regex(in: yaml))
        #expect(regex.contains("# bar") && !regex.contains("guide"))

        #expect(try Engine.parse(yaml).comments == ["trailing_whitespace": "        # see the guide"])
        for writer in ConfigWriter.allCases {
            let result = try written(yaml, by: writer)
            #expect(try self.regex(in: result) == regex)
            #expect(count("# see the guide", in: result) == 1)
            #expect(result.components(separatedBy: "# bar").count == 2)
        }
    }

    @Test("A line of the regex that reads like a top-level key gets no comment", arguments: ConfigWriter.allCases)
    func keyInRegex(writer: ConfigWriter) throws {
        let yaml = """
        custom_rules:
          no_foo:
            regex: |-
              foo
              excluded: bar
        # Not our code
        excluded:
          - Pods

        """
        #expect(try written(yaml, by: writer) == yaml + "opt_in_rules:\n  - empty_count\n")
    }

    // MARK: - What worked before

    @Test("These files are written as they are", arguments: [
        // Two spaces, and a comment level with `regex` or with the rule.
        "custom_rules:\n  no_foo:\n    regex: |-\n      foo\n    # see the guide\n",
        "custom_rules:\n  no_foo:\n    regex: |-\n      foo\n  # see the guide\n",
        // A comment in column 0.
        "custom_rules:\n  no_foo:\n    regex: |-\n      foo\n# see the guide\n",
        "custom_rules:\n  no_foo:\n    regex: |-\n      foo\n# see the guide\n# and the wiki\n",
        // A regex on one line, whose comment keeps its place however deep it is.
        "custom_rules:\n  no_foo:\n    regex: foo\n    # see the guide\n",
        "custom_rules:\n  no_foo:\n    regex: foo\n        # see the guide\n",
        "custom_rules:\n  no_foo:\n    regex: |-\n      foo\n    severity: error\n        # see the guide\n",
    ], ConfigWriter.allCases)
    func unchanged(section: String, writer: ConfigWriter) throws {
        let yaml = section + "trailing_whitespace: error\n"
        #expect(try written(yaml, by: writer) == yaml + "opt_in_rules:\n  - empty_count\n")
    }

    // MARK: - Rule Audit

    @MainActor
    @Test("Rule Audit's copies of the configs keep the regex", arguments: [
        "Sources/.swiftlint.yml", "parent.yml", "child.yml", ".swiftlint.yml",
    ])
    func auditCopies(place: String) throws {
        let workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("YAMLBlockScalarCommentTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: workspace) }
        var files = [
            ".swiftlint.yml": "parent_config: parent.yml\nchild_config: child.yml\n",
            "parent.yml": "reporter: json\n",
            "child.yml": "reporter: json\n",
            "Sources/A.swift": "let ab = foo as! Int\n",
        ]
        files[place, default: ""] += fourSpaces
        for (name, text) in files {
            let url = workspace.appendingPathComponent(name)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try text.write(to: url, atomically: true, encoding: .utf8)
        }

        let shadow = try SimulationWorkspaceBuilder().makeWorkspace(
            for: Workspace(path: workspace),
            baseConfigPath: nil
        )
        defer { shadow.cleanup() }
        try shadow.applyRule("empty_count", isOptIn: true, isAnalyzer: false, parameterOverrides: nil)

        let copy = try String(contentsOf: shadow.root.appendingPathComponent(place), encoding: .utf8)
        #expect(try regex(in: copy) == "foo\\ as")
    }
}
