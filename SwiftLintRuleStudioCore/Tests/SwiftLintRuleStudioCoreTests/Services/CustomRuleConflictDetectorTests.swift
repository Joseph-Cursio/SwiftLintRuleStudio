//
//  CustomRuleConflictDetectorTests.swift
//  SwiftLintRuleStudioTests
//
//  Tests for CustomRuleConflictDetector — flagging custom rules that share a
//  name with a built-in SwiftLint rule.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct CustomRuleConflictDetectorTests {

    private static let sourceConfig = #"""
    opt_in_rules:
      - force_unwrapping
    custom_rules:
      leading_whitespace:
        name: Tabs
        message: Use tab indentation
        regex: ^\t* +\t*\S
        severity: error
      tab_indentation:
        name: Tabs (renamed)
        regex: ^\t* +\t*\S
        severity: error
    """#

    private func makeConfig() throws -> YAMLConfig {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConflictTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let configPath = dir.appendingPathComponent(".swiftlint.yml")
        try Self.sourceConfig.write(to: configPath, atomically: true, encoding: .utf8)
        let engine = YAMLConfigurationEngine(configPath: configPath)
        try engine.load()
        return engine.getConfig()
    }

    // MARK: - Pure conflict detection

    @Test("a custom rule sharing a built-in name is flagged; a unique one is not")
    func testConflictDetection() {
        let detector = CustomRuleConflictDetector()
        let conflicts = detector.conflicts(
            customRuleIdentifiers: ["leading_whitespace", "tab_indentation"],
            builtInRuleIdentifiers: ["leading_whitespace", "force_cast", "todo"]
        )
        #expect(conflicts.map(\.ruleIdentifier) == ["leading_whitespace"])
    }

    @Test("no conflicts when nothing collides")
    func testNoConflicts() {
        let detector = CustomRuleConflictDetector()
        let conflicts = detector.conflicts(
            customRuleIdentifiers: ["tab_indentation"],
            builtInRuleIdentifiers: ["leading_whitespace", "force_cast"]
        )
        #expect(conflicts.isEmpty)
    }

    @Test("the advisory softly suggests renaming")
    func testAdvisoryMessage() {
        let conflict = CustomRuleConflict(ruleIdentifier: "leading_whitespace")
        #expect(conflict.message.contains("leading_whitespace"))
        #expect(conflict.message.contains("built-in"))
        #expect(conflict.message.contains("Consider renaming"))
        // Soft, not imperative.
        #expect(conflict.message.contains("you must") == false)
    }

    // MARK: - Extraction from a parsed config

    @Test("custom rule identifiers are read from the parsed config")
    func testCustomRuleIdentifiers() throws {
        let config = try makeConfig()
        let detector = CustomRuleConflictDetector()
        let identifiers = detector.customRuleIdentifiers(in: config)
        #expect(identifiers == ["leading_whitespace", "tab_indentation"])
    }

    @Test("a custom rule SwiftLint can't use is left out")
    func testUnusableCustomRule() throws {
        let config = try YAMLConfigurationEngine.parse("""
        custom_rules:
          force_cast: {regex: as, severity: high}
          todo: {regex: later}
        """)
        #expect(CustomRuleConflictDetector().customRuleIdentifiers(in: config) == ["todo"])
    }

    @Test("a name SwiftLint has since given up counts while the installed one has a rule by it")
    func testRenamedRule() throws {
        let config = try YAMLConfigurationEngine.parse("""
        custom_rules:
          redundant_optional_initialization: {regex: nil}
        """)
        func conflicts(with builtIn: String) -> [String] {
            CustomRuleConflictDetector()
                .conflicts(in: config, builtInRuleIdentifiers: [builtIn])
                .map(\.ruleIdentifier)
        }
        #expect(conflicts(with: "redundant_optional_initialization") == ["redundant_optional_initialization"])
        #expect(conflicts(with: "implicit_optional_initialization").isEmpty)
    }

    @Test("a linked config's custom rules don't count when SwiftLint drops it")
    func testRefusedLinkedConfig() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConflictTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        func conflicts(withTeam line: String) throws -> [String] {
            try "parent_config: team.yml\n"
                .write(to: root.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8)
            try "\(line)custom_rules: {force_cast: {regex: as}}\n"
                .write(to: root.appendingPathComponent("team.yml"), atomically: true, encoding: .utf8)
            let tree = ConfigTreeDiscovery().discover(in: root)
            return try CustomRuleConflictDetector()
                .conflicts(in: #require(tree.rootConfig), of: tree, builtInRuleIdentifiers: ["force_cast"])
                .map(\.ruleIdentifier)
        }
        #expect(try conflicts(withTeam: "") == ["force_cast"])
        #expect(try conflicts(withTeam: "child_config: other.yml\n").isEmpty)
    }

    @Test("a linked config's custom rules count for the root, not for the other folders")
    func testLinkedConfigs() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConflictTests-\(UUID().uuidString)", isDirectory: true)
        let sub = root.appendingPathComponent("Sub", isDirectory: true)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = [
            ".swiftlint.yml": "parent_config: team.yml\nchild_config: Sub/.swiftlint.yml\n",
            "team.yml": "custom_rules: {force_cast: {regex: as}}\n",
            "Sub/.swiftlint.yml": "custom_rules: {todo: {regex: later}}\n",
        ]
        for (path, text) in files {
            try text.write(to: root.appendingPathComponent(path), atomically: true, encoding: .utf8)
        }

        let tree = ConfigTreeDiscovery().discover(in: root)
        let named = tree.configs.map { config in
            CustomRuleConflictDetector()
                .conflicts(in: config, of: tree, builtInRuleIdentifiers: ["force_cast", "todo"])
                .map(\.ruleIdentifier)
        }
        #expect(named == [["force_cast", "todo"], ["todo"]])
    }

    @Test("end-to-end: detect the leading_whitespace collision in a real config")
    func testConflictsInConfig() throws {
        let config = try makeConfig()
        let detector = CustomRuleConflictDetector()
        let conflicts = detector.conflicts(
            in: config,
            builtInRuleIdentifiers: ["leading_whitespace", "trailing_whitespace", "force_cast"]
        )
        #expect(conflicts.map(\.ruleIdentifier) == ["leading_whitespace"])
    }
}
