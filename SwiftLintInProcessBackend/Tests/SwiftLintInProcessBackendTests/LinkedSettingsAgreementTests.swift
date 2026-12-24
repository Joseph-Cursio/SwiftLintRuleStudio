//
//  LinkedSettingsAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  What a file and the configs it pulls in set together, as Compare Configs, Branch Diff and the change summary
//  have it, checked against the linked SwiftLint (issue #296).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

/// Configs that pull each other in, and one file that says the same to SwiftLint.
struct LinkedSettingsCase: Sendable, CustomTestStringConvertible {
    let testDescription: String
    /// The files, by their paths from the workspace, which is two folders into a repository.
    let files: [String: String]
    let flat: String
    /// Whether the file alone says the same already, so that the case is about what the linked configs don't change.
    var isOverridden = false
    /// Whether SwiftLint also spells the paths alike. It lints the same files either way.
    var readsPathsAlike = true

    private static let both = "parent_config: ../team.yml\nchild_config: Strict/lint.yml\n"

    private static let unreadable = "line_length: [a]\nfile_length: abc\ntodo: 3.5\nopening_brace: ['1', 2]\n"

    static let all: [Self] = [
        Self(
            testDescription: "a rule only the parent sets",
            files: ["../team.yml": "line_length: 160\n", ".swiftlint.yml": both],
            flat: "line_length: 160\n"
        ),
        Self(
            testDescription: "a rule each sets, whole",
            files: [
                "../team.yml": "line_length:\n  warning: 160\n  ignores_urls: true\ntype_body_length: [300, 400]\n",
                ".swiftlint.yml": both + "line_length: 130\ntype_body_length: 200\nforce_cast: warning\n",
                "Strict/lint.yml": "type_body_length: [100, 200]\n",
            ],
            flat: "line_length: 130\ntype_body_length: [100, 200]\nforce_cast: warning\n"
        ),
        Self(
            testDescription: "a rule the file names and sets nothing for",
            files: ["../team.yml": "line_length: 160\n", ".swiftlint.yml": both + "line_length: {}\n"],
            flat: "disabled_rules: []\n",
            isOverridden: true
        ),
        Self(
            testDescription: "a rule the file names without a value",
            files: ["../team.yml": "line_length: 160\n", ".swiftlint.yml": both + "line_length:\n"],
            flat: "line_length:\n",
            isOverridden: true
        ),
        Self(
            testDescription: "a rule under its old name in one",
            files: [
                "../team.yml": "variable_name:\n  min_length: 5\n",
                ".swiftlint.yml": both + "identifier_name:\n  min_length: 2\n",
            ],
            flat: "identifier_name:\n  min_length: 2\n",
            isOverridden: true
        ),
        Self(
            testDescription: "paths, each from the folder of its config",
            files: [
                "../team.yml": "excluded: [Foo/Pods, Other]\n",
                ".swiftlint.yml": both + "excluded: [Generated]\n",
                "Strict/lint.yml": "excluded: [Old, ../Build]\n",
            ],
            flat: "excluded: [Pods, ../Other, Generated, Strict/Old, Build]\n"
        ),
        Self(
            testDescription: "a rule the file names without a value, which SwiftLint can't read",
            files: ["../team.yml": "force_cast: warning\n", ".swiftlint.yml": both + "force_cast:\n"],
            flat: "force_cast: warning\n"
        ),
        Self(
            testDescription: "rules the file sets to true, or to an empty block",
            files: [
                "../team.yml": "force_cast: warning\nline_length: 160\nidentifier_name: {min_length: 5}\n"
                    + "type_name: {min_length: 5}\nforce_try: warning\n",
                ".swiftlint.yml": both + "force_cast: true\nline_length: true\nidentifier_name: {}\n"
                    + "type_name: true\nforce_try: {}\n",
            ],
            flat: "force_cast: warning\nline_length: true\nidentifier_name: {}\n"
                + "type_name: {min_length: 5}\nforce_try: warning\n"
        ),
        Self(
            testDescription: "rules the file gives a list, a number or text that SwiftLint can't read",
            files: [
                "../team.yml": "line_length: 160\nfile_length: 500\ntodo: error\nopening_brace: error\n",
                ".swiftlint.yml": both + unreadable,
            ],
            flat: unreadable,
            isOverridden: true
        ),
        Self(
            testDescription: "rules that the file and its child_config give something SwiftLint rejects",
            files: [
                "../team.yml": "force_cast: warning\nfunction_body_length: 40\ntodo: error\n",
                ".swiftlint.yml": both + "force_cast: 130\nfunction_body_length: error\nforce_try: warning\n"
                    + "file_length: 300\n",
                "Strict/lint.yml": "force_try: {bogus: 1}\nfile_length: {warning: '250'}\ntodo: {severity: 3}\n",
            ],
            flat: "force_cast: warning\nfunction_body_length: 40\ntodo: error\nforce_try: warning\nfile_length: 300\n"
        ),
        Self(
            testDescription: "rules with one option SwiftLint rejects, and quoted switches",
            files: [
                "../team.yml": "file_header: {required_string: abc}\nfile_length: 500\nnesting: {type_level: 3}\n",
                ".swiftlint.yml": both + "opt_in_rules: [file_header]\nline_length: 130\nnesting: {type_level: '2'}\n"
                    + "todo: 'false'\nfile_length: \"true\"\n",
                "Strict/lint.yml": "file_header: {enabled: true}\nline_length: {warning: 90, ignores_urls: 3}\n",
            ],
            flat: "opt_in_rules: [file_header]\nfile_header: {required_string: abc}\nfile_length: \"true\"\n"
                + "line_length: 130\nnesting: {type_level: 3}\ntodo: 'false'\n"
        ),
        Self(
            testDescription: "a folder, written with a slash or without",
            files: ["../team.yml": "excluded: [Foo/Pods/, Foo/Gen]\n", ".swiftlint.yml": both + "excluded: [Pods]\n"],
            flat: "excluded: [Gen/, ./Pods/]\n",
            readsPathsAlike: false
        ),
        Self(
            testDescription: "a folder the first excludes and a later one includes with a slash, so both count",
            files: [
                "../team.yml": "excluded: [Foo/Gen/]\n",
                ".swiftlint.yml": both + "included: [Sources, Gen/]\n",
            ],
            flat: "included: [Sources, Gen/]\nexcluded: [Gen]\n"
        ),
        Self(
            testDescription: "a folder the second excludes and a later one includes, both with a slash",
            files: [
                ".swiftlint.yml": both + "excluded: [Strict/Gen/, Old]\n",
                "../team.yml": "line_length: 160\n",
                "Strict/lint.yml": "included: [Gen/]\n",
            ],
            flat: "line_length: 160\nincluded: [Strict/Gen/]\nexcluded: [Old]\n"
        ),
        Self(
            testDescription: "custom rules, together",
            files: [
                "../team.yml": "custom_rules:\n  one: {regex: 'one'}\n  two: {regex: 'two'}\n",
                ".swiftlint.yml": both + "custom_rules:\n  two: {regex: 'second'}\n",
                "Strict/lint.yml": "custom_rules:\n  three: {regex: 'three'}\n",
            ],
            flat: "custom_rules:\n  one: {regex: 'one'}\n  two: {regex: 'second'}\n  three: {regex: 'three'}\n"
        ),
        Self(
            testDescription: "a path one excludes and a later one includes, and the other way round",
            files: [
                "../team.yml": "excluded: [Foo/Sources]\nincluded: [Foo/Tests, Foo/Tools]\n",
                ".swiftlint.yml": both + "included: [Sources]\nexcluded: [Tests]\n",
            ],
            flat: "included: [Tools, Sources]\nexcluded: [Tests]\n"
        ),
        Self(
            testDescription: "the reporter, of the first alone",
            files: [
                "../team.yml": "reporter: json\n",
                ".swiftlint.yml": both + "reporter: csv\n",
                "Strict/lint.yml": "reporter: html\n",
            ],
            flat: "reporter: json\n"
        ),
        Self(
            testDescription: "the reporter, where the first names none",
            files: ["../team.yml": "line_length: 160\n", ".swiftlint.yml": both + "reporter: csv\n"],
            flat: "line_length: 160\n"
        ),
        Self(
            testDescription: "the lowest warning threshold",
            files: [
                "../team.yml": "warning_threshold: 9\n",
                ".swiftlint.yml": both + "warning_threshold: 7\n",
                "Strict/lint.yml": "warning_threshold: 5\n",
            ],
            flat: "warning_threshold: 5\n"
        ),
        Self(
            testDescription: "strict, of the last alone",
            files: [".swiftlint.yml": both + "strict: true\n", "Strict/lint.yml": "line_length: 160\n"],
            flat: "line_length: 160\n"
        ),
        Self(
            testDescription: "strict, in the last",
            files: ["../team.yml": "strict: false\n", ".swiftlint.yml": both, "Strict/lint.yml": "strict: true\n"],
            flat: "strict: true\n"
        ),
    ]
}

@MainActor
@Suite("What linked configs set together agrees with the linked SwiftLint")
struct LinkedSettingsAgreementTests {
    /// Each path relative to the workspace, whose folder has another name in each copy.
    private static func swiftLintReads(_ files: [String: String]) throws -> [String] {
        let (repository, workspace) = try makeWorkspace(files)
        defer { try? FileManager.default.removeItem(at: repository) }
        let settings = try SwiftLintConfigurationProbe.rootSettings(in: workspace)
        let top = repository.standardizedFileURL.path
        func portable(_ paths: [String]) -> [String] {
            paths.map { path in path.range(of: top).map { String(path[$0.upperBound...]) } ?? path }.sorted()
        }
        return [
            "included \(portable(settings.included))",
            "excluded \(portable(settings.excluded))",
            "reporter \(settings.reporter ?? "none")",
            "warning_threshold \(settings.warningThreshold.map(String.init) ?? "none")",
            "strict \(settings.strict)",
        ] + settings.customRules + settings.settings.map { "\($0) \($1)" }.sorted()
    }

    private static func makeWorkspace(_ files: [String: String]) throws -> (repository: URL, workspace: URL) {
        try ResolvedConfigReferencedAgreementTests.makeWorkspace(
            ReferencedConfigCase(name: "", files: files, chain: [], runs: false)
        )
    }

    @Test("The app finds no difference from one file that says the same", arguments: LinkedSettingsCase.all)
    func agreesWithSwiftLint(testCase: LinkedSettingsCase) throws {
        let flat = [".swiftlint.yml": testCase.flat]
        let own = try #require(testCase.files[".swiftlint.yml"])
        let reads = try Self.swiftLintReads(testCase.files)
        #expect(try !testCase.readsPathsAlike || reads == Self.swiftLintReads(flat))
        #expect(try (reads == Self.swiftLintReads([".swiftlint.yml": own])) == testCase.isOverridden)

        let (repository, workspace) = try Self.makeWorkspace(testCase.files)
        let (flatRepository, flatWorkspace) = try Self.makeWorkspace(flat)
        defer { [repository, flatRepository].forEach { try? FileManager.default.removeItem(at: $0) } }
        let result = try ConfigComparisonService().compare(
            config1: workspace.appending(path: ".swiftlint.yml"),
            label1: "Linked",
            config2: flatWorkspace.appending(path: ".swiftlint.yml"),
            label2: "Flat"
        )
        #expect(result.onlyInFirst.isEmpty && result.onlyInSecond.isEmpty)
        #expect(result.inBothDifferent.map(\.differences).isEmpty)
        #expect(result.pathDifferences.isEmpty)
        #expect(result.otherDifferences == ["child_config removed", "parent_config removed"])
    }

    @Test("The rules that take a key without a value for a setting are SwiftLint's")
    func blankRules() {
        // SwiftLint 0.65.1 as released does with this one too. The commit linked here is from before that.
        let released: Set = ["unowned_variable_capture"]
        let takingNothing = SwiftLintConfigurationProbe.rulesReading(NSNull()).union(released)
        #expect(LinkedSettings.rulesTakingNothing == takingNothing)
        #expect(SwiftLintConfigurationProbe.rulesReading(true).union(released) == takingNothing)
        #expect(SwiftLintConfigurationProbe.rulesReading(["a"]).union(released) == takingNothing)
        #expect(SwiftLintConfigurationProbe.rulesReading(3.5).union(released) == takingNothing)
        #expect(SwiftLintConfigurationProbe.rulesReading("abc") == LinkedSettings.rulesTakingText)
        let takingBlock = SwiftLintConfigurationProbe.rulesReading([String: Any]()).union(released)
        #expect(LinkedSettings.rulesTakingAnEmptyBlock == takingBlock.subtracting(takingNothing + ["custom_rules"]))
    }
}
