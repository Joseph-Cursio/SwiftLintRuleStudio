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

    @Test("Every other key is read, whatever its type", arguments: [
        "1: a\n", "true: a\n", "~: a\n", "2024-01-01: a\n", "\"\": a\n", "? a\n: b\n", "!!str 5: a\n",
        "base: &base {a: b}\nother:\n  <<: *base\n", "a: 9223372036854775807:00\n",
    ])
    func otherKeysLoad(yaml: String) throws {
        #expect(try ConfigurationYAML.load(yaml) is [String: Any])
    }
}
