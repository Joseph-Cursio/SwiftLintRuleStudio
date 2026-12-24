//
//  ImpactSimulatorPatternsEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Regexes SwiftLint matches against a file's whole path: a custom rule's `included` and `excluded`, and the
//  `excluded_paths` of `file_name`. A copy of the workspace has other folders above it, so there one may come out
//  differently, and the simulation must stop (#335).
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudioCore
import Testing

nonisolated private let isSwiftLintInstalled = [
    "/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint", "/usr/bin/swiftlint",
].contains { FileManager.default.fileExists(atPath: $0) }

// @MainActor for the reason ImpactSimulatorShadowEndToEndTests gives.
@MainActor
@Suite(.enabled(if: isSwiftLintInstalled))
struct ImpactSimulatorPatternsEndToEndTests {
    /// Settings for a rule, `file_name` or custom, with a regex for paths, in a workspace that breaks it in each file.
    nonisolated struct Pattern: Sendable, CustomTestStringConvertible {
        let rule: String
        let regex: String
        /// Where SwiftLint finds violations; nil where the simulation stops instead of counting them.
        let violations: [String]?

        var testDescription: String { "\(rule): \(regex)" }
        var config: String {
            guard rule == "custom_rules" else {
                return "excluded: [none]\nfile_name:\n  excluded_paths: ['\(regex)']\n"
            }
            return "excluded: [none]\nonly_rules: [todo]\ncustom_rules:\n  no_wrong:\n    regex: Wrong\n"
                + "    included: '\(regex)'\n"
        }
    }

    nonisolated static let patterns = [
        // They come out the same in the copy.
        Pattern(rule: "custom_rules", regex: "/ws/.*", violations: ["A.swift"]),
        Pattern(rule: "custom_rules", regex: "${PWD}/A", violations: ["A.swift"]),
        Pattern(rule: "custom_rules", regex: "/sub/", violations: ["S.swift"]),
        Pattern(rule: "file_name", regex: "/ws/", violations: ["K.swift", "S.swift"]),
        // The copy of the folder has another name, and one of the workspace lies elsewhere.
        Pattern(rule: "custom_rules", regex: "/kit/.*", violations: nil),
        Pattern(rule: "custom_rules", regex: "^<base>/ws/", violations: nil),
        Pattern(rule: "file_name", regex: "/kit/", violations: nil),
        Pattern(rule: "file_name", regex: "^<base>/", violations: nil),
    ]

    @Test("a regex for paths counts, or stops the simulation where the copy would differ", arguments: patterns)
    func comparesPathPatterns(pattern: Pattern) async throws {
        let folders = try AuditedFolders(.neitherInPrivate)
        defer { folders.remove() }
        let wrong = "struct Wrong {}\n"
        try folders.write([
            "ws/A.swift": wrong, "<far>/kit/K.swift": wrong, "<far>/kit/sub/S.swift": wrong,
            "ws/.swiftlint.yml": pattern.config,
        ])
        try folders.link("ws/Linked", to: "<far>/kit")

        if let violations = pattern.violations {
            #expect(try await folders.simulate(pattern.rule) == violations)
            return
        }
        let error = await #expect(throws: MirrorUnsupportedSetupError.self) {
            try await folders.simulate(pattern.rule)
        }
        #expect(error?.reason.contains("against the whole path of a file") == true, "\(error?.reason ?? "")")
        // It matters to no other rule.
        #expect(try await folders.simulate("line_length").isEmpty)
    }

    @Test("options to simulate stand in for a regex for paths in the file")
    func checksPatternsToSimulate() async throws {
        let folders = try AuditedFolders(.neitherInPrivate)
        defer { folders.remove() }
        try folders.write([
            "ws/A.swift": "struct Wrong {}\n",
            "ws/.swiftlint.yml": "file_name:\n  excluded_paths: ['^<base>/']\n",
        ])
        let isKept = ["excluded_paths": AnyCodable(["/Generated/"])]
        #expect(try await folders.simulate("file_name", options: isKept) == ["A.swift"])
        await #expect(throws: MirrorUnsupportedSetupError.self) {
            try await folders.simulate("file_name", options: ["excluded_paths": AnyCodable([folders.base.path])])
        }
    }

    /// A workspace with custom rules, and where SwiftLint finds violations of the rule audited; nil where the
    /// simulation stops instead of counting them.
    nonisolated struct Setup: Sendable, CustomTestStringConvertible {
        let testDescription: String
        var paths = ""
        var files: [String: String] = [:]
        /// What the custom rules `wrong` and `other` say after their `regex`.
        var wrong = ""
        var other = ""
        var rule = "custom_rules"
        let violations: [String]?

        var config: String {
            paths + "custom_rules:\n  wrong:\n    regex: Wrong\n\(wrong)  other:\n    regex: Nothing\n\(other)"
        }
    }

    nonisolated private static let aboveWorkspace = "    included: '^<base>/ws/'\n"

    nonisolated static let setups = [
        // The path SwiftLint has for the file is the one through the link.
        Setup(
            testDescription: "a regex for a link `included` names",
            paths: "included: [A.swift, Linked]\n",
            wrong: "    included: '^<base>/ws/Linked/'\n",
            violations: nil
        ),
        Setup(
            testDescription: "a regex for files SwiftLint doesn't lint",
            paths: "excluded: [Generated]\n",
            files: ["ws/Generated/G.swift": "struct Wrong {}\n"],
            wrong: "    excluded: '^<base>/ws/Generated/'\n",
            violations: ["A.swift", "K.swift", "S.swift"]
        ),
        Setup(
            testDescription: "a regex of another rule",
            paths: "excluded: [none]\ndisabled_rules: [wrong]\n",
            other: aboveWorkspace,
            rule: "wrong",
            violations: ["A.swift", "K.swift", "S.swift"]
        ),
        Setup(
            testDescription: "a regex of a rule that is off",
            paths: "excluded: [none]\ndisabled_rules: [custom_rules, other]\n",
            other: aboveWorkspace,
            violations: ["A.swift", "K.swift", "S.swift"]
        ),
        Setup(
            testDescription: "a regex of a rule `only_rules` leaves out",
            paths: "excluded: [none]\nonly_rules: [wrong]\n",
            other: aboveWorkspace,
            violations: ["A.swift", "K.swift", "S.swift"]
        ),
        Setup(
            testDescription: "a regex of a rule that runs with `custom_rules` in `only_rules`",
            paths: "excluded: [none]\nonly_rules: [custom_rules, wrong]\n",
            other: aboveWorkspace,
            violations: nil
        ),
        Setup(
            testDescription: "a regex of a rule only a folder's `only_rules` leaves out",
            paths: "excluded: [none]\n",
            files: ["ws/N/.swiftlint.yml": "only_rules: [wrong]\n", "ws/N/N.swift": "struct Wrong {}\n"],
            other: aboveWorkspace,
            violations: nil
        ),
        Setup(
            testDescription: "a regex of a rule a child config replaces",
            paths: "excluded: [none]\nchild_config: child.yml\n",
            files: ["ws/child.yml": "custom_rules:\n  wrong:\n    regex: Wrong\n"],
            wrong: aboveWorkspace,
            violations: ["A.swift", "K.swift", "S.swift"]
        ),
        Setup(
            testDescription: "a regex in a folder's own config",
            paths: "excluded: [none]\n",
            files: ["<far>/kit/.swiftlint.yml": "custom_rules:\n  wrong:\n    regex: Wrong\n    included: /kit/\n"],
            violations: nil
        ),
        Setup(
            testDescription: "a regex in the config of a folder with a link to a file",
            files: [
                "ws/N/.swiftlint.yml": "custom_rules:\n  wrong:\n    regex: Wrong\n    excluded: '^<base>/ws/N/'\n",
            ],
            violations: nil
        ),
        // Whether it has nothing to turn off depends on whether the custom rule is for the file.
        Setup(
            testDescription: "a command that turns off a rule with a regex",
            paths: "excluded: [none]\ndisabled_rules: [superfluous_disable_command]\n",
            files: ["ws/A.swift": "struct Wrong {} // swiftlint:disable:this wrong\n"],
            wrong: "    excluded: '^<base>/ws/'\n",
            rule: "superfluous_disable_command",
            violations: nil
        ),
        Setup(
            testDescription: "a command for another rule than the one with a regex",
            paths: "excluded: [none]\ndisabled_rules: [superfluous_disable_command]\n",
            files: ["ws/A.swift": "struct Wrong {} // swiftlint:disable:this todo\n"],
            wrong: aboveWorkspace,
            rule: "superfluous_disable_command",
            violations: ["A.swift"]
        ),
        Setup(
            testDescription: "no command, and a rule with a regex",
            paths: "excluded: [none]\ndisabled_rules: [superfluous_disable_command]\n",
            wrong: aboveWorkspace,
            rule: "superfluous_disable_command",
            violations: []
        ),
    ]

    @Test("only a regex that says something of the files linted for the rule stops the simulation", arguments: setups)
    func comparesPatternsInEffect(setup: Setup) async throws {
        let folders = try AuditedFolders(.neitherInPrivate)
        defer { folders.remove() }
        let wrong = "struct Wrong {}\n"
        try folders.write([
            "ws/A.swift": wrong, "<far>/kit/K.swift": wrong, "<far>/kit/sub/S.swift": wrong,
            "ws/.swiftlint.yml": setup.config,
        ])
        try folders.write(setup.files)
        try folders.link("ws/Linked", to: "<far>/kit")
        if setup.files.keys.contains("ws/N/.swiftlint.yml") { try folders.link("ws/N/L.swift", to: "../A.swift") }

        guard let violations = setup.violations else {
            await #expect(throws: MirrorUnsupportedSetupError.self) { try await folders.simulate(setup.rule) }
            return
        }
        #expect(try await folders.simulate(setup.rule) == violations)
    }

    @Test("`file_name` settings SwiftLint rejects leave those of a parent config in effect")
    func readsPatternsBehindInvalidOnes() async throws {
        let folders = try AuditedFolders(.neitherInPrivate)
        defer { folders.remove() }
        try folders.write([
            "ws/A.swift": "struct Wrong {}\n",
            "parent.yml": "file_name:\n  excluded_paths: ['^<base>/ws/']\n",
            "ws/.swiftlint.yml": "parent_config: ../parent.yml\nfile_name:\n  excluded_paths: ['*.swift']\n",
        ])
        await #expect(throws: MirrorUnsupportedSetupError.self) { try await folders.simulate("file_name") }
    }

    /// SwiftLint has the files by the path the workspace is open at if nothing is excluded, and by their real one if
    /// something is.
    @Test(
        "a regex counts for a workspace open through a link as SwiftLint has its files",
        arguments: [("^${PWD}/A", false), ("^${PWD}/A", true), ("/up/ws/", false)]
    )
    func comparesPathsThroughLinkedFolder(regex: String, excludes: Bool) async throws {
        let folders = try AuditedFolders(.neitherInPrivate)
        defer { folders.remove() }
        try folders.write([
            "ws/A.swift": "struct Wrong {}\n",
            "ws/.swiftlint.yml": (excludes ? "excluded: [none]\n" : "")
                + "custom_rules:\n  wrong:\n    regex: Wrong\n    included: '\(regex)'\n",
        ])
        try folders.link("up", to: "<base>")

        if regex.contains("PWD"), !excludes {
            #expect(try await folders.simulate("custom_rules", openAt: "up/ws") == ["A.swift"])
        } else {
            await #expect(throws: MirrorUnsupportedSetupError.self) {
                try await folders.simulate("custom_rules", openAt: "up/ws")
            }
        }
    }

    @Test("a regex without a wildcard at its start matches the same paths", arguments: [
        (".*Tests.*", "Tests.*"), (".*?Tests", ".*?Tests"), (".*+Tests", ".*+Tests"), (".*", ""), ("^.*a", "^.*a"),
        (".*|Tests", "|Tests"),
    ])
    func dropsLeadingWildcard(pattern: String, expected: String) {
        #expect(RulePathPatterns.withoutLeadingWildcard(pattern) == expected)
    }
}
