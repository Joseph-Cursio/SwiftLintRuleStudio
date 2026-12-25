//
//  RuleParameterValues+Lists.swift
//  SwiftLintRuleStudio
//
//  The options that are lists: what the editor shows of an entry, and what it writes for one.
//

import Foundation
import SwiftLintCLISeam

/// The editor shows each entry of a list as text, and takes a new one as text. The file has to get what SwiftLint wants
/// there: with one entry of another kind, it ignores all of the rule's settings.
extension RuleParameterValues {
    /// What the entries of a list are.
    public enum EntryKind: Sendable {
        case text
        case number
        /// Lists of texts, such as the kinds of declaration that share a place in `type_contents_order`.
        case list
        /// Blocks, such as a `min` and a `max`, or a ``YAMLTaggedValue``. The editor can't make one.
        case block
    }

    /// The lists of blocks that are empty by default. SwiftLint prints `[]` for them, as it does for a list of texts.
    private static let listsOfBlocks: Set<String> = ["allowed_transitive_imports", "exclude_ranges"]

    /// What the entries of `param`, a list, are. The defaults tell. Without any they are texts, even if the file has
    /// numbers there: SwiftLint's lists of anything else have defaults, or are in ``listsOfBlocks``. Lists and blocks
    /// in the file still count, so that a list this app doesn't know keeps them.
    public func entryKind(for param: RuleParameter) -> EntryKind {
        if Self.listsOfBlocks.contains(param.name) {
            return .block
        }
        let defaults = param.defaultValue.value as? [Any] ?? []
        let entries = defaults.isEmpty ? self.entries(for: param) : defaults
        if !defaults.isEmpty, defaults.allSatisfy({ $0 is Int || $0 is Double }) {
            return .number
        }
        if entries.contains(where: { $0 is [String: Any] || $0 is YAMLTaggedValue }) {
            return .block
        }
        return entries.contains { $0 is [Any] } ? .list : .text
    }

    /// The entries of `param` as the editor shows them, or those of its default if it has none of its own.
    public func arrayValue(for param: RuleParameter) -> [String] {
        entries(for: param).map { AnyCodable($0).displayText }
    }

    /// Whether `text`, typed by the user, can be an entry of `param`.
    public func canAddEntry(_ text: String, to param: RuleParameter) -> Bool {
        Self.entry(from: text, as: entryKind(for: param)) != nil
    }

    /// Adds `text`, typed by the user, to the end of `param`. Does nothing if it can't be an entry.
    public mutating func addEntry(_ text: String, to param: RuleParameter) {
        let kind = entryKind(for: param)
        guard let entry = Self.entry(from: text, as: kind) else { return }
        setValue(Self.repaired(entries(for: param), kind: kind) + [entry], for: param)
    }

    /// Takes the entry at `index` out of `param`.
    public mutating func removeEntry(at index: Int, from param: RuleParameter) {
        var remaining = entries(for: param)
        guard remaining.indices.contains(index) else { return }
        let kind = entryKind(for: param)
        remaining.remove(at: index)
        setValue(Self.repaired(remaining, kind: kind), for: param)
    }

    /// The entries of `param`. A single value in the file is a list of one, as it is to SwiftLint. A `!!set` is a list
    /// too, which SwiftLint takes for any option it takes the set for.
    private func entries(for param: RuleParameter) -> [Any] {
        guard let stored = values[param.name]?.value, !(stored is YAMLNullOrDate) else {
            return param.defaultValue.value as? [Any] ?? []
        }
        return YAMLTaggedValue.entries(of: stored) ?? [stored]
    }

    /// The entry `text` stands for, or nil if there is none of this kind.
    private static func entry(from text: String, as kind: EntryKind) -> Any? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        switch kind {
        case .text:
            return trimmed.isEmpty ? nil : trimmed

        case .number:
            if let whole = Int(trimmed) {
                return whole
            }
            return Double(trimmed).flatMap { $0.isFinite ? $0 : nil }

        case .list:
            let ends = CharacterSet(charactersIn: "[]\"'").union(.whitespaces)
            let texts = trimmed.split(separator: ",").map { $0.trimmingCharacters(in: ends) }.filter { !$0.isEmpty }
            return texts.isEmpty ? nil : texts

        case .block:
            return nil
        }
    }

    /// `entries` as SwiftLint wants them in a list of this `kind`. One that is wrong would keep it from reading the
    /// rule's settings. Such are the texts this app used to write for anything else (#309): `'60'`, `'["case"]'` and
    /// `'["min": 1.0]'`. So are numbers in a list of texts, written without quotes. In a list of lists, a text such
    /// as `case` is fine.
    private static func repaired(_ entries: [Any], kind: EntryKind) -> [Any] {
        entries.map { entry in
            guard let text = entry as? String else {
                let isScalar = !(entry is [Any] || entry is [String: Any] || entry is YAMLTaggedValue)
                return kind == .text && isScalar ? AnyCodable(entry).displayText : entry
            }
            switch kind {
            case .text:
                return text

            case .number:
                return Self.entry(from: text, as: kind) ?? text

            case .list:
                return text.hasPrefix("[") ? Self.entry(from: text, as: kind) ?? text : text

            case .block:
                return block(from: text) ?? text
            }
        }
    }

    /// The block in `text`, written as Swift prints a dictionary: `["min": 1.0, "max": 5.0]`. To YAML, that is a list
    /// of blocks with a key each.
    private static func block(from text: String) -> [String: Any]? {
        guard let pairs = try? ConfigurationYAML.load(text) as? [[String: Any]], !pairs.isEmpty else { return nil }
        return pairs.reduce(into: [:]) { block, pair in
            block.merge(pair) { first, _ in first }
        }
    }
}
