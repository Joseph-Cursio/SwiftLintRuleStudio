//
//  RawConfigKeysTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Unquoted words YAML has a type for and SwiftLint reads as text (#275). Which are which was tried with
//  swiftlint 0.65.1.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

nonisolated struct RawConfigKeysTests {
    private func read(_ yaml: String) throws -> RawConfigKeys {
        let file = FileManager.default.temporaryDirectory.appending(path: "RawConfigKeysTests-\(UUID().uuidString).yml")
        defer { try? FileManager.default.removeItem(at: file) }
        try yaml.write(to: file, atomically: true, encoding: .utf8)
        return try #require(RawConfigKeys.read(file))
    }

    static let words = [
        "yes", "Yes", "no", "NO", "on", "off", "0x10", "0o17", "0b11", "1_000", "1:30", "1:30.5", ".inf", "-.inf",
        ".nan", "99999999999999999999",
    ]

    @Test("a word SwiftLint reads as text is text, alone and in a list", arguments: words)
    func wordIsText(word: String) throws {
        let keys = try read("""
            excluded: [\(word), Gen]
            included: \(word)
            parent_config: \(word)
            child_config: \(word)
            """)
        #expect(keys.excluded == [word, "Gen"])
        #expect(keys.included == [word])
        #expect(keys.parentConfig == word)
        #expect(keys.childConfig == word)
        #expect(keys.isExact)
    }

    @Test("a list with a number, a switch, a date or an empty item in it is no list, as to SwiftLint",
          arguments: ["2024", "010", "+5", "1.5", ".5", "1e3", "true", "False", "~", "", "2020-01-01", "!!int 5"])
    func listIsIgnored(item: String) throws {
        let keys = try read("excluded:\n  - Gen\n  - \(item)\n")
        #expect(keys.excluded.isEmpty)
        #expect(!keys.isExact)
    }

    @Test("a rule list with such a word in it clashes with only_rules, as in SwiftLint")
    func ruleListClashes() throws {
        #expect(try read("only_rules: [todo]\ndisabled_rules: [no]\n").hasOnlyRulesConflict)
        #expect(try !read("only_rules: [todo]\ndisabled_rules: [5]\n").hasOnlyRulesConflict)
    }
}
