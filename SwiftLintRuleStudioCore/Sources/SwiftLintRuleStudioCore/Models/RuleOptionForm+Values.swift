//
//  RuleOptionForm+Values.swift
//  SwiftLintRuleStudio
//
//  Whether SwiftLint takes a value for an option of some form
//

import Foundation

extension RuleOptionForm {
    /// Whether SwiftLint takes `value` for an option of this form.
    func takes(_ value: Any) -> Bool {
        switch self {
        case .flag: value is Bool
        case .number: value is Int
        case .text: value is String
        case .name(let names): Self.isName(value, in: names)
        case .severity: Self.severity(in: value) == .valid
        case .severityOrOff: Self.isSeverityOrOff(value)
        case .levels: Self.levels(in: value) == .valid
        case .delimiters: Self.areDelimiters(value)
        default: Self.all(value, satisfy: takesEntry)
        }
    }

    /// Whether SwiftLint takes `entry` in a list of this form.
    private func takesEntry(_ entry: Any) -> Bool {
        switch self {
        case .texts: entry is String
        case .names(let names): Self.isName(entry, in: names)
        case .groups(let names): Self.all(entry) { Self.isName($0, in: names) }
        case .decimals: entry is Double || entry is Int
        case .patterns: Self.isPattern(entry)
        case .codePoints: Self.isCodePoint(entry)
        case .ranges: Self.isRange(entry)
        case .transitiveImports: Self.isTransitiveImport(entry)
        default: false
        }
    }

    /// Whether `value` is of another type than the one text, number or switch the option is. Rule Detail shows the
    /// default for such a value.
    func isOfAnotherType(_ value: Any) -> Bool {
        switch self {
        case .flag, .number, .text: !takes(value)
        case .name: !(value is String)
        default: false
        }
    }

    /// What SwiftLint finds where it looks for a severity or for levels.
    enum Finding {
        case valid
        /// Nothing of the kind. Some rules ignore that.
        case nothing
        case invalid
    }

    static func severity(in value: Any) -> Finding {
        guard let text = value as? String ?? (value as? [String: Any])?["severity"] as? String else { return .nothing }
        return Severity(rawValue: text.lowercased()) == nil ? .invalid : .valid
    }

    static func levels(in value: Any) -> Finding {
        if value is Int || (value as? [Int])?.isEmpty == false { return .valid }
        guard let block = value as? [String: Any] else { return .nothing }
        let levels = [RuleParameterValues.warningLevel, RuleParameterValues.errorLevel]
        return levels.allSatisfy { block[$0].map { $0 is Int } ?? true } ? .valid : .invalid
    }

    static func isSeverityOrOff(_ value: Any) -> Bool {
        (value as? String).map { $0.lowercased() == "off" || severity(in: $0) == .valid } ?? true
    }

    /// The options are those SwiftLint makes the expression with, and decide with the text whether it can.
    static func isPattern(_ value: Any, options: NSRegularExpression.Options = [
        .anchorsMatchLines, .dotMatchesLineSeparators,
    ]) -> Bool {
        (value as? String).map { (try? NSRegularExpression(pattern: $0, options: options)) != nil } ?? false
    }

    private static func all(_ value: Any, satisfy isTaken: (Any) -> Bool) -> Bool {
        // Not a set, which SwiftLint takes for a single value here.
        (value as? YAMLTaggedValue)?.isEmptyList == true || (value as? [Any] ?? [value]).allSatisfy(isTaken)
    }

    private static func isName(_ value: Any, in names: Set<String>) -> Bool {
        (value as? String).map(names.contains) ?? false
    }

    private static func isCodePoint(_ value: Any) -> Bool {
        (value as? String).flatMap { UInt32($0, radix: 16) }.flatMap(UnicodeScalar.init) != nil
    }

    private static func isRange(_ value: Any) -> Bool {
        let block = value as? [String: Any]
        return block?["min"] is Double && block?["max"] is Double
    }

    private static func isTransitiveImport(_ value: Any) -> Bool {
        guard let block = value as? [String: Any],
              Set(block.keys) == ["module", "allowed_transitive_imports"] else { return false }
        return block["module"] is String && block["allowed_transitive_imports"] is [String]
    }

    private static func areDelimiters(_ value: Any) -> Bool {
        guard let block = value as? [String: String] else { return false }
        return block["opening"] != nil && block["closing"] != nil
    }
}
