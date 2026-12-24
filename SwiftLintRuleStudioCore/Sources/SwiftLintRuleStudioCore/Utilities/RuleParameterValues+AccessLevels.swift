//
//  RuleParameterValues+AccessLevels.swift
//  SwiftLintRuleStudio
//
//  The lists of access levels that `missing_docs` has under `warning` and `error`.
//

import SwiftLintCLISeam

/// SwiftLint has the default levels under `warning` only when the file names none under `warning` or `error`. A level
/// that is there twice, in one list or both, keeps it from reading any of the rule's settings. The editor offers
/// `warning` alone, since SwiftLint prints no `error` by default.
extension RuleParameterValues {
    private static let accessLevels: Set<String> = ["private", "fileprivate", "internal", "package", "public", "open"]

    /// Leaves `warning` empty where SwiftLint has no levels there, for those under `error`. An empty list on its own
    /// is the default.
    mutating func readAccessLevels() {
        let warning = values[Self.warningLevel]?.value
        let isEmptyList = (warning as? [Any])?.isEmpty == true
        if hasErrorAccessLevels, warning == nil || isEmptyList || warning is YAMLNullOrDate {
            values[Self.warningLevel] = AnyCodable([String]())
        } else if isEmptyList {
            values[Self.warningLevel] = nil
        }
    }

    /// Whether SwiftLint reads levels under `error`.
    private var hasErrorAccessLevels: Bool {
        !errorAccessLevels.isEmpty
    }

    private var errorAccessLevels: Set<String> {
        guard let levels = Self.accessLevels(in: values[Self.errorLevel]) else { return [] }
        let distinct = Set(levels)
        return distinct.count == levels.count ? distinct : []
    }

    /// Changes the levels under `warning` in `overrides`, what a save writes, to what SwiftLint can read: each once,
    /// and none that `error` has. Beside levels under `error`, they are written even when they are the default.
    func writeAccessLevels(to overrides: inout [String: AnyCodable], default defaultLevels: AnyCodable?) {
        guard let levels = Self.accessLevels(in: values[Self.warningLevel] ?? defaultLevels) else { return }
        var used = errorAccessLevels
        let kept = levels.filter { used.insert($0).inserted }
        if hasErrorAccessLevels {
            overrides[Self.warningLevel] = kept.isEmpty ? nil : AnyCodable(kept)
        } else if kept.count < levels.count {
            overrides[Self.warningLevel] = AnyCodable(kept) == defaultLevels ? nil : AnyCodable(kept)
        }
    }

    /// Whether the levels under `warning` are the ones `other` has, also those that a save leaves out. Taking one of
    /// those out is a change: SwiftLint can read the settings then.
    func hasSameAccessLevels(as other: Self, parameters: [RuleParameter]?) -> Bool {
        let defaultLevels = parameters?.first { $0.name == Self.warningLevel }?.defaultValue
        return Self.accessLevels(in: values[Self.warningLevel] ?? defaultLevels)
            == Self.accessLevels(in: other.values[Self.warningLevel] ?? defaultLevels)
    }

    /// The levels in `value`, a list or a single one. Nil if it has anything else.
    private static func accessLevels(in value: AnyCodable?) -> [String]? {
        let levels = value?.value as? [String] ?? (value?.value as? String).map { [$0] }
        return levels.flatMap { accessLevels.isSuperset(of: $0) ? $0 : nil }
    }
}
