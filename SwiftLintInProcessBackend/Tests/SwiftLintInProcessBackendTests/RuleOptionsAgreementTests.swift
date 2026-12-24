//
//  RuleOptionsAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  Which values Core takes for a rule's options, checked against the linked SwiftLint (issue #329)
//

import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
@Suite("The values that count for a rule's options are the ones the linked SwiftLint takes")
struct RuleOptionsAgreementTests {
    /// Of every type an option can have, and the wrong ones.
    private static let values = [
        "true", "false", "'true'", "5", "0", "-5", "5.5", "1.0", "'5'", "", "~", "2020-01-01", "abc", "''", "'('",
        "[]", "[abc]", "[abc, abd]", "[abc, 5]", "[5]", "[5, 6]", "[5, 6, 7]", "[5.5, 6]", "['5']", "[true]", "[~]",
        "['(']", "[[abc]]", "[[]]", "[{}]", "{}", "{bogus: 1}", "{bogus: abc}",
        // Severities and levels.
        "warning", "Error", "off", "Off", "[warning]", "{severity: error}", "{severity: abc}", "{severity: 3}",
        "{warning: 5}", "{warning: 5, error: 6}", "{error: 6}", "{warning: a}", "{warning: 5, error: a}",
        "{warning: 5, error: }", "{warning: 5.5}",
        // Characters, versions and access levels.
        "00A0", "[00A0, 200B]", "D800", "110000", "'13.1'", "13.1.2", "13.1.2.x", "'13.'", "public", "[public, open]",
        "[public, public]", "pubic", "Public",
        // The options that are blocks.
        "{min: 1.0, max: 2.0}", "[{min: 1.0, max: 2.0}]", "[{min: 1, max: 2}]", "[{min: 1.0}]",
        "{opening: '<', closing: '>'}", "{opening: '<'}", "{opening: '<', closing: 5}",
        "{opening: '<', closing: '>', bogus: abc}", "{module: Foo, allowed_transitive_imports: [Bar]}",
        "[{module: Foo, allowed_transitive_imports: [Bar]}]", "[{module: Foo, allowed_transitive_imports: Bar}]",
        "[{module: Foo}]", "[{module: Foo, allowed_transitive_imports: [Bar], bogus: 1}]",
    ]

    /// Blocks in which one option decides on another, or a key isn't an option.
    nonisolated private static let blocks: [String: [String]] = [
        "deployment_target": [
            "{bogus: 1}", "{enabled: true}", "{iOS_deployment_target: 13, bogus: 1}", "{severity: error}",
            "{iOS_deployment_target: 13, enabled: true}", "{iOS_deployment_target: 13, severity: Error}",
            "{iOS_deployment_target: 13, severity: 3}", "{iOS_deployment_target: 13, macOS_deployment_target: a}",
            "{OSX_deployment_target: 10}", "{iosapplicationextension_deployment_target: 10}",
        ],
        "file_header": [
            "{enabled: true}", "{enabled: 'true'}", "{enabled: false}", "{required_string: abc, enabled: true}",
            "{required_string: abc, enabled: 'false'}", "{required_string: abc, bogus: 1}", "{bogus: abc}",
            "{required_string: '(', required_pattern: '('}", "{required_pattern: '('}", "{severity: error}",
            "{required_pattern: 'SWIFTLINT_CURRENT_FILENAME ('}", "{required_string: abc, forbidden_pattern: '('}",
            "{forbidden_string: abc, forbidden_pattern: '('}", "{required_string: abc, severity: abc}",
        ],
        "generic_type_name": ["{min_length: true, max_length: 5}"],
        "identifier_name": [
            "{min_length: true, max_length: {warning: a}}", "{max_length: true, min_length: {warning: a}}",
            "{unallowed_symbols_severity: 3, validates_start_with_lowercase: abc}",
            "{min_length: 3, validates_start_with_lowercase: abc}", "{min_length: true, additional_operators: 5}",
        ],
        "line_length": ["{warning: 90, ignores_urls: 3}", "{warning: 90, bogus: 3}", "{warning: 90, enabled: true}"],
        "missing_docs": [
            "{warning: open, error: open}", "{warning: [open, 5], error: open}", "{error: pubic}", "{error: public}",
            "{warning: 5, error: [public, open]}", "{warning: open, excludes_extensions: 3}", "{severity: abc}",
        ],
        "multiline_call_arguments": [
            "{max_number_of_single_line_parameters: 1, allows_single_line: false}",
            "{max_number_of_single_line_parameters: 2, allows_single_line: false}",
            "{max_number_of_single_line_parameters: 2, allows_single_line: true}",
        ],
        "multiline_parameters": ["{max_number_of_single_line_parameters: 2, allows_single_line: false}"],
        "required_enum_case": [
            "{Foo: {bar: error}}", "{Foo: {bar: 3}}", "{Foo: error}", "{severity: error}", "{severity: 3}",
            "{Foo: {bar: error}, severity: error}", "{Foo: {bar: error}, enabled: true}", "{enabled: true}",
            "{Foo: {}, Bar: 1}",
        ],
        "type_name": ["{min_length: {warning: a}}", "{max_length: abc, validate_protocols: 3}"],
    ]

    /// SwiftLint 0.65.1 as released no longer has it. The commit linked here is from before that.
    private static let removedSince: Set = ["allow_multiline_func"]

    /// What the app and SwiftLint say of `value` for `ruleId`, if that isn't the same.
    private static func difference(for ruleId: String, value: String) throws -> String? {
        let yaml = "\(ruleId): \(value)"
        let parsed = try #require(try ConfigurationYAML.compose(yaml)?.mapping?[ruleId])
        let isRead = SwiftLintConfigurationProbe.canRead(try YAMLConfigurationEngine.nodeToAny(parsed), for: ruleId)
        for text in [yaml, try YAMLConfigurationEngine.serialize(YAMLConfigurationEngine.parse(yaml))] {
            let config = try YAMLConfigurationEngine.parse(text)
            let isTaken = LinkedSettings.emptyRules(in: config.passthroughNodes).contains(ruleId)
                || config.ruleSettings.contains { LinkedSettings.takes($1, for: $0, in: config) }
            // A save leaves out what sets nothing.
            guard isTaken == isRead || text != yaml && config == YAMLConfigurationEngine.YAMLConfig() else {
                return "\(text): SwiftLint \(isRead ? "takes" : "rejects") it"
            }
        }
        return nil
    }

    @Test("Every option of every rule, with a value of every type")
    func everyOption() throws {
        var differences: [String] = []
        for (ruleId, options) in SwiftLintConfigurationProbe.ruleOptions where ruleId != "custom_rules" {
            for option in options.subtracting(Self.removedSince) where option != "severity" && !option.hasPrefix("{") {
                for value in Self.values {
                    if let difference = try Self.difference(for: ruleId, value: "{\(option): \(value)}") {
                        differences.append(difference)
                    }
                }
            }
        }
        #expect(differences.isEmpty, "\(differences.sorted().joined(separator: "\n"))")
    }

    /// SwiftLint has no list of its names to compare with, so one that is new there goes unnoticed.
    @Test("Every name the app knows for an option, and no other spelling")
    func everyName() throws {
        for (ruleId, options) in SwiftLintConfigurationProbe.ruleOptions {
            for option in options {
                let names: Set<String> = switch RuleOptionForm.of(option, in: ruleId) {
                case .name(let names), .names(let names), .groups(let names): names
                default: []
                }
                for name in names {
                    for value in [name, "[\(name)]", "[[\(name)]]", "'\(name) '", "[\(name), abc]", "[[\(name)], 5]"] {
                        #expect(try Self.difference(for: ruleId, value: "{\(option): \(value)}") == nil)
                    }
                }
            }
        }
    }

    @Test("Blocks that are more than their options", arguments: blocks.keys.sorted())
    func wholeBlock(ruleId: String) throws {
        for block in Self.blocks[ruleId] ?? [] {
            #expect(try Self.difference(for: ruleId, value: block) == nil)
        }
    }

    @Test("The options the app has a form for are SwiftLint's")
    func noOther() {
        // The commit linked here is from before SwiftLint 0.65.1, and doesn't have these.
        let linked = SwiftLintConfigurationProbe.ruleOptions.merging([
            "no_empty_block": ["allow_compact_empty_blocks"],
            "unowned_variable_capture": ["allow_explicit_unsafe_unowned"],
        ]) { $0.union($1) }
        for (ruleId, options) in RuleOptionForm.knownOptions {
            #expect(options.subtracting(linked[ruleId] ?? []).isEmpty)
        }
    }

    @Test("A quoted switch is a text", arguments: ["'true'", "\"false\""])
    func quotedSwitch(value: String) throws {
        for ruleId in SwiftLintConfigurationProbe.ruleOptions.keys where ruleId != "custom_rules" {
            #expect(try Self.difference(for: ruleId, value: value) == nil)
        }
    }
}
