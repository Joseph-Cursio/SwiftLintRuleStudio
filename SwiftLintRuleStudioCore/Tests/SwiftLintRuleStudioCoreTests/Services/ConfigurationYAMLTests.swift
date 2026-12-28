//
//  ConfigurationYAMLTests.swift
//  SwiftLintRuleStudioCoreTests
//

import Foundation
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import Testing

/// Yams ends the process when it makes values of YAML with a list or a mapping for a key. SwiftLint
/// reads its configs with Yams, so it crashes on one, and Rule Audit did too (#177).
struct ConfigurationYAMLTests {
    nonisolated static let unusable = [
        "? [a, b]\n: c\n", "{a: b}: c\n", "rules:\n  ? - a\n  : b\n", "- {[a]: b}\n", "excluded: !!set {? [a]}\n",
        "base: &base {? [a] : b}\nother:\n  <<: *base\n", "key: &key [a]\n? *key\n: b\n",
        "? {=: a}\n: b\n",
        "excluded: " + String(repeating: "[", count: 60) + "{[a]: b}" + String(repeating: "]", count: 60),
    ]

    private func write(_ yaml: String) throws -> URL {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).yml")
        try yaml.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    @Test("A key that is a list or a mapping is an error wherever it is", arguments: unusable)
    func unusableKeyThrows(yaml: String) throws {
        let file = try write(yaml)
        defer { try? FileManager.default.removeItem(at: file) }

        #expect(throws: (any Error).self) { try ConfigurationYAML.load(yaml) }
        #expect(throws: YAMLConfigError.self) { try YAMLConfigurationEngine.parse(yaml) }
        #expect(RawConfigKeys.read(file) == nil)
        #expect(LoadedConfig.read(file).failsInSwiftLint)
        #expect(throws: MirrorConfigWriteError.self) {
            try MirrorConfigWriteError.checkReadable(file, writtenFor: ".swiftlint.yml")
        }
    }

    @Test("The error says where the key is")
    func errorNamesThePlace() {
        let error = #expect(throws: (any Error).self) { try ConfigurationYAML.load("excluded: []\n? [a, b]\n: c\n") }
        #expect(error?.localizedDescription.contains("line 2, column 3") == true)
    }

    @Test("A text that isn't YAML is an error of one line that says where (#370)", arguments: [
        (
            "disabled_rules: [todo\nline_length: 120\n",
            "did not find expected ',' or ']' at line 2, column 12, "
                + "while parsing a flow sequence from line 1, column 17"
        ),
        (
            "disabled_rules:\n  - todo\n\t- force_cast\n",
            "found a tab character that violates indentation at line 3, column 1, "
                + "while scanning a plain scalar from line 2, column 5"
        ),
        (
            "line_length: 100\nexcluded: [Pods]\nline_length: 120\n",
            "more than one \"line_length\" in the same mapping, the first at line 1, column 1"
        ),
        (
            "b: 1\nb: 2\n\"a\\nc\": 1\n\"a\\nc\": 2\n",
            "more than one \"a\\nc\" in the same mapping, the first at line 3, column 1, and more than one \"b\""
        ),
        (
            "a: 1\n---\nb: 2\n",
            "expected a single document in the stream, but found another document at line 2, column 1"
        ),
        ("a: 1\r\nb: x\u{1}\r\n", "control characters are not allowed at line 2, column 5"),
        ("a: *base\n", "found undefined alias at line 1, column 4"),
    ])
    func invalidYAMLNamesThePlace(yaml: String, message: String) throws {
        let error = #expect(throws: InvalidYAMLError.self) { try ConfigurationYAML.load(yaml) }
        #expect(error?.localizedDescription == message)
        let parsing = #expect(throws: YAMLConfigError.self) { try YAMLConfigurationEngine.parse(yaml) }
        #expect(parsing?.localizedDescription == "Failed to parse YAML: \(message)")
    }

    @Test("Every other key is read, whatever its type", arguments: [
        "1: a\n", "true: a\n", "~: a\n", "2024-01-01: a\n", "\"\": a\n", "? a\n: b\n", "!!str 5: a\n",
        "base: &base {a: b}\nother:\n  <<: *base\n", "a: 9223372036854775807:00\n",
    ])
    func otherKeysLoad(yaml: String) throws {
        #expect(try ConfigurationYAML.load(yaml) is [String: Any])
    }

    /// Texts with a value inside `depth` lists and mappings.
    private func nested(to depth: Int) -> [String] {
        [
            "a: " + String(repeating: "[", count: depth - 1) + "x" + String(repeating: "]", count: depth - 1),
            String(repeating: "{a: ", count: depth) + "x" + String(repeating: "}", count: depth),
            (0..<depth).map { String(repeating: " ", count: $0) + "a:\n" }.joined()
                + String(repeating: " ", count: depth) + "x\n",
            String(repeating: "- ", count: depth) + "x\n",
            // Two are for the mapping and the list of the last line.
            "a0: &a0 x\n" + (1..<depth).map { "a\($0): &a\($0) [*a\($0 - 1)]\n" }.joined(),
        ]
    }

    /// Tests run on background threads, whose stack overflows at some 200 levels in a debug build (#279).
    @Test("Lists and mappings nested too deeply are an error, not a crash", arguments: [101, 400, 990, 1_500])
    func deepNestingThrows(depth: Int) throws {
        for yaml in nested(to: depth) {
            let file = try write(yaml)
            defer { try? FileManager.default.removeItem(at: file) }

            #expect(throws: (any Error).self) { try ConfigurationYAML.compose(yaml) }
            #expect(throws: YAMLConfigError.self) { try YAMLConfigurationEngine.parse(yaml) }
            #expect(RawConfigKeys.read(file) == nil)
            #expect(LoadedConfig.read(file).failsInSwiftLint)
        }
    }

    @Test("Nesting at the limit is read, and one level more is refused with its place")
    func nestingAtTheLimit() throws {
        for yaml in nested(to: 100) {
            #expect(try ConfigurationYAML.load(yaml) != nil)
        }
        for yaml in nested(to: 101) {
            let error = #expect(throws: NestingTooDeepError.self) { try ConfigurationYAML.load(yaml) }
            #expect(error?.localizedDescription.hasPrefix("the value at line ") == true)
        }
    }

    @Test("A long config that isn't deep is read, with more of its entries than levels are allowed")
    func longConfigLoads() throws {
        let rules = (0..<500).map { "rule_\($0)" }
        let text = "reporter: yes\nexcluded: ['${HERE}/Pods']\ndisabled_rules:\n" + rules.map { "  - \($0)\n" }.joined()
        let dict = try ConfigurationYAML
            .load(text) { $0.replacingOccurrences(of: "${HERE}", with: "/here") } as? [String: Any]
        #expect(dict?["disabled_rules"] as? [String] == rules)
        #expect(dict?["reporter"] as? String == "yes", "text to SwiftLint, as in a short config")
        #expect(dict?["excluded"] as? [String] == ["/here/Pods"])
    }
}
