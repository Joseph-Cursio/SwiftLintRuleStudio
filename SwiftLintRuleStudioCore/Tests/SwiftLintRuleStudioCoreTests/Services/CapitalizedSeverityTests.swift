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
        #expect(try YAMLConfigurationEngine.serialize(config) == "todo:\n  severity: error\n")
    }
}
