//
//  CustomRuleSettings.swift
//  SwiftLintRuleStudio
//
//  Whether SwiftLint can use the settings of a custom rule.
//

import Foundation
import Yams

/// The settings of one custom rule, checked as SwiftLint's `RegexConfiguration` does. SwiftLint warns of one whose
/// settings it can't use, then goes on as though the file didn't define it.
struct CustomRuleSettings {
    private static let executionModes: Set<String> = ["swiftsyntax", "sourcekit", "default"]
    /// The names SourceKit has for the kinds of text in Swift code.
    private static let syntaxKinds: Set<String> = [
        "argument", "attribute.builtin", "attribute.id", "buildconfig.id", "buildconfig.keyword", "comment",
        "comment.mark", "comment.url", "doccomment", "doccomment.field", "identifier", "keyword", "number",
        "objectliteral", "operator", "parameter", "placeholder", "pounddirective.keyword", "string",
        "string_interpolation_anchor", "typeidentifier",
    ]

    private let values: [String: Node]

    init(_ entries: [(name: String, value: Node)]) {
        values = Dictionary(entries.map { ($0.name, $0.value) }) { first, _ in first }
    }

    var areUsable: Bool {
        guard let regex = values["regex"].flatMap(Self.text), let groups = Self.captureGroups(in: regex) else {
            return false
        }
        let paths = ["included", "excluded"].flatMap { texts($0) ?? [] }
        guard paths.allSatisfy({ Self.captureGroups(in: $0) != nil }) else { return false }
        if let severity = values["severity"].flatMap(Self.text),
           !["warning", "error"].contains(severity.lowercased()) {
            return false
        }
        if let group = values["capture_group"]?.scalar.map(YAMLConfigurationEngine.parseScalarValue) as? Int,
           !(0...groups).contains(group) {
            return false
        }
        return Self.isExecutionMode(values["execution_mode"]) && hasUsableMatchKinds
    }

    /// The regexes for the paths of the files the rule is for, and of those it isn't, in a workspace at
    /// `workspacePath`.
    func pathPatterns(workspacePath: String) -> (included: [String], excluded: [String]) {
        (texts("included", workspacePath) ?? [], texts("excluded", workspacePath) ?? [])
    }

    /// SwiftLint takes one of the two keys, not both.
    private var hasUsableMatchKinds: Bool {
        let matched = texts("match_kinds")
        let excluded = texts("excluded_match_kinds")
        guard matched == nil || excluded == nil else { return false }
        return (matched ?? excluded ?? []).allSatisfy { Self.syntaxKinds.contains($0.lowercased()) }
    }

    /// Whether SwiftLint can use `node` as an execution mode. It ignores what isn't text.
    static func isExecutionMode(_ node: Node?) -> Bool {
        node.flatMap(text).map(executionModes.contains) ?? true
    }

    /// The texts under `key`: a list of nothing else, or a single one.
    private func texts(_ key: String, _ workspacePath: String = "/") -> [String]? {
        guard let node = values[key] else { return nil }
        guard let items = node.sequence else { return Self.text(node, workspacePath).map { [$0] } }
        let texts = items.compactMap { Self.text($0, workspacePath) }
        return texts.count == items.count ? texts : nil
    }

    private static func text(_ node: Node) -> String? {
        // The workspace's path isn't known here, but to a regex one path is as good as another.
        text(node, "/")
    }

    private static func text(_ node: Node, _ workspacePath: String) -> String? {
        let value = node.scalar.map(YAMLConfigurationEngine.parseScalarValue) as? String
        return value.map { ConfigPathVariables.fillEvery($0, workspacePath: workspacePath) }
    }

    /// Nil for a text that is no regex.
    private static func captureGroups(in pattern: String) -> Int? {
        let options: NSRegularExpression.Options = [.anchorsMatchLines, .dotMatchesLineSeparators]
        return (try? NSRegularExpression(pattern: pattern, options: options))?.numberOfCaptureGroups
    }
}
