//
//  RuleParameterValues.swift
//  SwiftLintRuleStudio
//
//  Resolves typed parameter values for the rule parameter editor.
//  Encapsulates the read-with-default fallback chain that previously lived
//  inline in SwiftUI Binding closures, so the logic can be unit-tested
//  independently of the view layer. Lists are in RuleParameterValues+Lists.swift.
//

import Foundation

/// Mutable wrapper around a `[String: AnyCodable]` parameter dictionary that
/// resolves typed values for a `RuleParameter`, falling back to the
/// parameter's `defaultValue` and then to a type-appropriate zero value
/// when no usable value is available.
///
/// An option that is missing has its default. In the file that isn't so for a rule's error level: SwiftLint has none
/// when the file sets the warning level alone. So here that is a value of its own; see ``init(readFrom:)`` and
/// ``overrides(of:)``.
public struct RuleParameterValues: Sendable {
    /// Underlying parameter storage. Reads and writes flow through this dictionary
    /// so callers can round-trip the wrapper back into the source of truth.
    public var values: [String: AnyCodable]

    public init(values: [String: AnyCodable] = [:]) {
        self.values = values
    }

    /// The options `settings`, a rule's settings in the file, has.
    public init(readFrom settings: RuleConfiguration?) {
        values = settings?.parameters ?? [:]
        if values[Self.warningLevel]?.value is Int, values[Self.errorLevel] == nil {
            values[Self.errorLevel] = Self.noLevel
        }
        readAccessLevels()
    }

    // MARK: - Warning and Error Levels

    /// Stands for an error level the rule doesn't have. No file has it: SwiftLint takes no `error: null` or the like.
    private struct NoLevel: Sendable, CustomStringConvertible {
        let description = "no error level"
    }

    static let warningLevel = "warning"
    static let errorLevel = "error"
    private static let noLevel = AnyCodable(NoLevel())

    /// Whether `param` is the error level of a rule with a warning level beside it, which can do without one.
    public static func isErrorLevel(_ param: RuleParameter, among parameters: [RuleParameter]) -> Bool {
        param.name == errorLevel && param.type == .integer
            && parameters.contains { $0.name == warningLevel && $0.type == .integer }
    }

    /// Whether the rule has an error level. Without one, SwiftLint reports all of its violations as warnings.
    public var hasErrorLevel: Bool {
        !(values[Self.errorLevel]?.value is NoLevel)
    }

    /// Takes the rule's error level away, or gives it the default one if it has none.
    public mutating func setHasErrorLevel(_ hasLevel: Bool) {
        guard hasLevel != hasErrorLevel else { return }
        values[Self.errorLevel] = hasLevel ? nil : Self.noLevel
    }

    // MARK: - Typed Readers

    /// Returns the stored `Int` for `param`, the parameter's default `Int`, or `0`.
    public func intValue(for param: RuleParameter) -> Int {
        if let stored = values[param.name]?.value as? Int {
            return stored
        }
        return param.defaultValue.value as? Int ?? 0
    }

    /// Returns the stored `Bool` for `param`, the parameter's default `Bool`, or `false`.
    public func boolValue(for param: RuleParameter) -> Bool {
        if let stored = values[param.name]?.value as? Bool {
            return stored
        }
        return param.defaultValue.value as? Bool ?? false
    }

    /// Returns the stored `String` for `param`, the parameter's default `String`, or `""`.
    public func stringValue(for param: RuleParameter) -> String {
        if let stored = values[param.name]?.value as? String {
            return stored
        }
        return param.defaultValue.value as? String ?? ""
    }

    // MARK: - Writer

    /// Wraps `raw` in an `AnyCodable` and stores it under `param.name`,
    /// replacing any existing entry. Used by the editor's `Binding.set` closures.
    public mutating func setValue(_ raw: Any, for param: RuleParameter) {
        values[param.name] = AnyCodable(raw)
    }

    /// The values a save writes: those that differ from the default in `parameters`, SwiftLint's list of the rule's
    /// options, and those of options that aren't in it. Without a list, that is all of them.
    ///
    /// The levels are written so that SwiftLint reads them as they are here. Beside a warning level it goes by an
    /// error level only if the file has one, so that one is written even when it is the default. Without an error
    /// level, the warning level is written even then: SwiftLint takes both defaults when the file has neither.
    /// Lists of access levels are in RuleParameterValues+AccessLevels.swift.
    public func overrides(of parameters: [RuleParameter]?) -> [String: AnyCodable] {
        let defaults = Dictionary((parameters ?? []).map { ($0.name, $0.defaultValue) }) { first, _ in first }
        var values = values
        // Where the file has the name of an access level under `error`, though the rule's levels are numbers.
        if defaults[Self.warningLevel]?.value is Int, (values[Self.warningLevel]?.value as? [Any])?.isEmpty == true {
            values[Self.warningLevel] = nil
        }
        var overrides = values.filter { name, value in value != defaults[name] }
        if !hasErrorLevel {
            overrides[Self.errorLevel] = nil
            if defaults[Self.errorLevel] != nil {
                overrides[Self.warningLevel] = values[Self.warningLevel] ?? defaults[Self.warningLevel]
            }
        } else if overrides[Self.warningLevel]?.value is Int, overrides[Self.errorLevel] == nil {
            overrides[Self.errorLevel] = defaults[Self.errorLevel]
        }
        writeAccessLevels(to: &overrides, default: defaults[Self.warningLevel])
        return overrides
    }

    /// The defaults in `parameters` of the options that `settings` has, written so that SwiftLint reads them as they
    /// are: with the warning level, the error level too.
    static func defaults(
        of parameters: [RuleParameter]?,
        setIn settings: RuleConfiguration
    ) -> [String: AnyCodable] {
        var names = Set((settings.parameters ?? [:]).keys)
        if names.contains(warningLevel) { names.insert(errorLevel) }
        let defaults = (parameters ?? []).filter { names.contains($0.name) }.map { ($0.name, $0.defaultValue) }
        return Dictionary(defaults) { first, _ in first }
    }
}
