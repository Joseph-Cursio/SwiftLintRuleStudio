//
//  CapitalizedSeverityTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A rule's severity with a capital letter, which SwiftLint reads as it does a lowercase one
//

@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct CapitalizedSeverityTests {
    @Test("a block's severity is read and kept", arguments: ["Error", "ERROR", "error"])
    func block(severity: String) throws {
        let config = try YAMLConfigurationEngine.parse("todo:\n  severity: \(severity)\n")
        #expect(config.settings(of: "todo")?.severity == .error)
        #expect(try YAMLConfigurationEngine.serialize(config) == "todo:\n  severity: \(severity)\n")
    }

    @Test("a save leaves such a block as it is written, until the severity changes")
    func save() throws {
        let block = "todo:\n  # inside\n  severity: Error # tail\n  only:\n    - TODO # one\n"
        var config = try YAMLConfigurationEngine.parse(block)
        config.disabledRules = ["colon"]
        #expect(try YAMLConfigurationEngine.serialize(config, preservingLayoutOf: block).contains(block))

        config.setSettings(RuleConfiguration(severity: .warning), of: "todo")
        #expect(try YAMLConfigurationEngine.serialize(config).contains("todo:\n  severity: warning\n"))
    }
}
