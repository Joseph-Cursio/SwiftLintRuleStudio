//
//  ImpactSimulatorUntouchedEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Configs that turning a rule on leaves alone, a folder's own and those the root config pulls in, say in the copy
//  SwiftLint lints what they say in the workspace, also with settings that set nothing (#339).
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
struct ImpactSimulatorUntouchedEndToEndTests {
    /// Where a config is that gives a rule other settings than the one before it.
    nonisolated enum Place: CaseIterable, Sendable {
        case folder
        case childConfig
        case parentConfig

        /// The configs of a workspace, with `earlier` in one and `later` in one that SwiftLint reads after it.
        func configs(earlier: String, later: String) -> [String: String] {
            switch self {
            case .folder:
                ["ws/.swiftlint.yml": earlier, "ws/Sources/.swiftlint.yml": later]

            case .childConfig:
                ["ws/.swiftlint.yml": "child_config: child.yml\n" + earlier, "ws/child.yml": later]

            case .parentConfig:
                [
                    "ws/.swiftlint.yml": "parent_config: parent.yml\n",
                    "ws/parent.yml": "parent_config: first.yml\n" + later,
                    "ws/first.yml": earlier,
                ]
            }
        }
    }

    /// What two configs have for a rule, and whether `Sources/A.swift` breaks it then. It breaks each with the
    /// settings the rule has by default, and none with those of `earlier`.
    nonisolated struct Settings: Sendable, CustomTestStringConvertible {
        let rule: String
        let earlier: String
        let later: String
        var isBroken = true

        var testDescription: String { "\(rule): \(later)" }
    }

    nonisolated static let settings = [
        Settings(rule: "line_length", earlier: "500", later: "{}"),
        Settings(rule: "line_length", earlier: "500", later: ""),
        Settings(rule: "line_length", earlier: "500", later: "true"),
        Settings(rule: "line_length", earlier: "500", later: "false"),
        Settings(rule: "line_length", earlier: "500", later: "{enabled: true}"),
        Settings(rule: "line_length", earlier: "500", later: "{enabled: false}"),
        Settings(rule: "line_length", earlier: "500", later: "{enabled: false, warning: 80}"),
        Settings(rule: "file_name", earlier: "{excluded: [A.swift]}", later: "{}"),
        Settings(rule: "identifier_name", earlier: "{excluded: [ab]}", later: "{}"),
        // For some rules SwiftLint rejects a bare switch, and keeps what it has.
        Settings(rule: "identifier_name", earlier: "{excluded: [ab]}", later: "true", isBroken: false),
        // `file_header` reads every key in its block, and rejects one with `enabled`.
        Settings(
            rule: "file_header",
            earlier: "{required_string: Header}",
            later: "{enabled: true, required_string: none}",
            isBroken: false
        ),
    ]

    @Test("settings that set nothing count as they do for SwiftLint", arguments: settings, Place.allCases)
    func countsAsSwiftLintDoes(settings: Settings, place: Place) async throws {
        let folders = try AuditedFolders(.neitherInPrivate)
        defer { folders.remove() }
        try folders.write(place.configs(
            earlier: "\(settings.rule): \(settings.earlier)\n",
            later: "\(settings.rule): \(settings.later)\n"
        ))
        let long = String(repeating: "x", count: 130)
        try folders.write(["ws/Sources/A.swift": "// Header\nlet ab = \"\(long)\"\nstruct Wrong {}\n"])
        let expected = settings.isBroken ? ["A.swift"] : []

        #expect(try await folders.simulate(settings.rule) == expected)
    }

    @Test("a `rules` block, which SwiftLint doesn't know, turns nothing off", arguments: Place.allCases)
    func ignoresLegacyRulesBlock(place: Place) async throws {
        let folders = try AuditedFolders(.neitherInPrivate)
        defer { folders.remove() }
        try folders.write(place.configs(earlier: "excluded: [none]\n", later: "rules:\n  force_cast: false\n"))
        try folders.write(["ws/Sources/A.swift": "let one = two as! Int\n"])

        #expect(try await folders.simulate("force_cast") == ["A.swift"])
    }

    /// What two configs have for `file_name`, the earlier one a regex that matches no path in the copy, and where
    /// SwiftLint finds violations of the rule audited; nil where the simulation stops instead of counting them.
    nonisolated struct ExcludedPaths: Sendable, CustomTestStringConvertible {
        var rule = "file_name"
        /// Whether the root config is the later one, with a `parent_config`, or the earlier, with a `child_config`.
        var isRootLater = false
        let later: String
        let violations: [String]?

        var testDescription: String { "\(rule): \(later) in \(isRootLater ? "the root config" : "a child config")" }
        var configs: [String: String] {
            let regex = "file_name: {excluded_paths: ['^<base>/ws/']}\n"
            let other = "file_name: \(later)\n"
            let root = "opt_in_rules: [file_name]\n"
            return isRootLater
                ? ["ws/.swiftlint.yml": root + "parent_config: other.yml\n" + other, "ws/other.yml": regex]
                : ["ws/.swiftlint.yml": root + "child_config: other.yml\n" + regex, "ws/other.yml": other]
        }
    }

    nonisolated private static let commandsRule = "superfluous_disable_command"

    nonisolated static let excludedPaths = [
        // The defaults take the place of the regex.
        ExcludedPaths(later: "{}", violations: ["A.swift"]),
        ExcludedPaths(later: "true", violations: ["A.swift"]),
        ExcludedPaths(isRootLater: true, later: "{}", violations: ["A.swift"]),
        ExcludedPaths(isRootLater: true, later: "false", violations: ["A.swift"]),
        ExcludedPaths(rule: commandsRule, later: "{}", violations: []),
        // SwiftLint rejects these, and the regex stays.
        ExcludedPaths(later: "{severity: 3}", violations: nil),
        ExcludedPaths(later: "{severity: ~, enabled: false}", violations: nil),
        ExcludedPaths(isRootLater: true, later: "{severity: 3}", violations: nil),
        ExcludedPaths(rule: commandsRule, later: "{severity: 3}", violations: nil),
        // Enabling another rule leaves these out of the root config.
        ExcludedPaths(rule: commandsRule, isRootLater: true, later: "false", violations: nil),
        ExcludedPaths(rule: commandsRule, isRootLater: true, later: "{enabled: false}", violations: nil),
        ExcludedPaths(
            rule: commandsRule,
            isRootLater: true,
            later: "{enabled: false, excluded_paths: [/none/]}",
            violations: nil
        ),
    ]

    @Test("a regex for paths stops the simulation unless a later entry hides it", arguments: excludedPaths)
    func comparesExcludedPaths(setup: ExcludedPaths) async throws {
        let folders = try AuditedFolders(.neitherInPrivate)
        defer { folders.remove() }
        try folders.write(setup.configs)
        let command = setup.rule == Self.commandsRule ? " // swiftlint:disable:this file_name" : ""
        try folders.write(["ws/A.swift": "struct Wrong {}\(command)\n"])

        guard let violations = setup.violations else {
            await #expect(throws: MirrorUnsupportedSetupError.self) { try await folders.simulate(setup.rule) }
            return
        }
        #expect(try await folders.simulate(setup.rule) == violations)
    }
}
