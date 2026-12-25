//
//  Rule.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import Foundation

/// Categories of SwiftLint rules
public enum RuleCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case style
    case lint
    case metrics
    case performance
    case idiomatic

    nonisolated public var id: String { rawValue }

    nonisolated public var displayName: String {
        rawValue.capitalized
    }
}

/// Severity level for rule violations
public enum Severity: String, Codable, CaseIterable, Identifiable, Sendable {
    case warning
    case error

    nonisolated public var id: String { rawValue }

    nonisolated public var displayName: String {
        rawValue.capitalized
    }
}

/// Parameter for configurable rules
nonisolated public struct RuleParameter: Codable, Hashable, Sendable {
    public let name: String
    public let type: ParameterType
    public let defaultValue: AnyCodable
    public let description: String?

    nonisolated public init(name: String, type: ParameterType, defaultValue: AnyCodable, description: String? = nil) {
        self.name = name
        self.type = type
        self.defaultValue = defaultValue
        self.description = description
    }
}

nonisolated public enum ParameterType: String, Codable, Sendable {
    case integer
    case string
    case boolean
    case array
}

// Helper for encoding/decoding Any values
// Safety invariant: Only stores JSON primitives (Int, String, Bool, Double, arrays thereof)
// which are all Sendable. The decoder enforces this by only accepting these types.
nonisolated public struct AnyCodable: Codable, Hashable, @unchecked Sendable {
    // Safety: Only stores JSON primitives (Int, String, Bool, Double, arrays thereof).
    // `let` prevents mutation after init, and @unchecked Sendable documents this
    // type's thread-safety guarantee.
    public let value: Any

    public init(_ value: Any) {
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let int = try? container.decode(Int.self) {
            value = int
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let array = try? container.decode([Self].self) {
            value = array.map(\.value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported type")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch value {
        case let int as Int:
            try container.encode(int)

        case let string as String:
            try container.encode(string)

        case let bool as Bool:
            try container.encode(bool)

        case let nullOrDate as YAMLNullOrDate:
            try container.encode(nullOrDate.description)

        case let tagged as YAMLTaggedValue:
            try container.encode(tagged.description)

        case let array as [Any]:
            try container.encode(array.map { Self($0) })

        default:
            let context = EncodingError.Context(
                codingPath: [],
                debugDescription: "Unsupported type"
            )
            throw EncodingError.invalidValue(value, context)
        }
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        canonical(lhs.value) == canonical(rhs.value)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(Self.canonical(value))
    }

    /// The value as a reader sees it in YAML: `[a, b]` for a list, `{error: 1, warning: 2}` for
    /// a block, with its keys sorted so the same value always reads the same.
    public var displayText: String {
        Self.display(value)
    }

    /// The value's description, with a dictionary's keys sorted at every level. A dictionary
    /// describes itself in hash order, which differs from one parse of a file to the next, so
    /// comparing plain descriptions made a nested block like `min_length: {warning: 2, error: 1}`
    /// differ from itself.
    private static func canonical(_ value: Any, nested: Bool = false) -> String {
        switch value {
        case let dictionary as [String: Any]:
            let entries = dictionary.sorted { $0.key < $1.key }
                .map { "\(String(reflecting: $0.key)): \(canonical($0.value, nested: true))" }
            return "[" + (entries.isEmpty ? ":" : entries.joined(separator: ", ")) + "]"

        case let array as [Any]:
            return "[" + array.map { canonical($0, nested: true) }.joined(separator: ", ") + "]"

        default:
            // Inside a collection, as in the collection's own description, a string keeps its quotes.
            return nested ? String(reflecting: value) : String(describing: value)
        }
    }

    private static func display(_ value: Any) -> String {
        switch value {
        case let dictionary as [String: Any]:
            let entries = dictionary.sorted { $0.key < $1.key }.map { "\($0.key): \(display($0.value))" }
            return "{" + entries.joined(separator: ", ") + "}"

        case let array as [Any]:
            return "[" + array.map(display).joined(separator: ", ") + "]"

        default:
            return String(describing: value)
        }
    }
}

/// Represents a SwiftLint rule with all its metadata
public struct Rule: Identifiable, Codable, Hashable, Sendable {
    public let id: String // rule identifier (e.g., "force_cast")
    public let name: String
    public let description: String
    public let category: RuleCategory
    public let isOptIn: Bool
    public let isAnalyzer: Bool
    /// Whether this rule relies on SourceKit. The sandboxed (Mac App Store)
    /// edition disables SourceKit, so these rules cannot be evaluated there —
    /// see `isUnavailableForLinting(capabilities:)`.
    public let usesSourceKit: Bool
    public var severity: Severity?
    public let parameters: [RuleParameter]?
    public let triggeringExamples: [String]
    public let nonTriggeringExamples: [String]
    public let documentation: URL?

    // Configuration state (not from SwiftLint, managed by app)
    public var isEnabled: Bool = false
    public var configuredSeverity: Severity?
    public var configuredParameters: [String: AnyCodable]?

    // Additional metadata from generate-docs
    public var supportsAutocorrection: Bool = false
    public var minimumSwiftVersion: String?
    public var defaultSeverity: Severity?
    public var markdownDocumentation: String?

    nonisolated public init(
        id: String,
        name: String,
        description: String,
        category: RuleCategory,
        isOptIn: Bool,
        isAnalyzer: Bool = false,
        usesSourceKit: Bool = false,
        severity: Severity? = nil,
        parameters: [RuleParameter]? = nil,
        triggeringExamples: [String] = [],
        nonTriggeringExamples: [String] = [],
        documentation: URL? = nil,
        isEnabled: Bool = false,
        configuredSeverity: Severity? = nil,
        configuredParameters: [String: AnyCodable]? = nil,
        supportsAutocorrection: Bool = false,
        minimumSwiftVersion: String? = nil,
        defaultSeverity: Severity? = nil,
        markdownDocumentation: String? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.category = category
        self.isOptIn = isOptIn
        self.isAnalyzer = isAnalyzer
        self.usesSourceKit = usesSourceKit
        self.severity = severity
        self.parameters = parameters
        self.triggeringExamples = triggeringExamples
        self.nonTriggeringExamples = nonTriggeringExamples
        self.documentation = documentation
        self.isEnabled = isEnabled
        self.configuredSeverity = configuredSeverity
        self.configuredParameters = configuredParameters
        self.supportsAutocorrection = supportsAutocorrection
        self.minimumSwiftVersion = minimumSwiftVersion
        self.defaultSeverity = defaultSeverity
        self.markdownDocumentation = markdownDocumentation
    }

    /// Whether the current app edition's in-app linter cannot evaluate this rule.
    ///
    /// The sandboxed (Mac App Store) edition disables SourceKit, so SourceKit-backed
    /// rules produce no violations there. This does not prevent the rule from being
    /// written to `.swiftlint.yml` — the generated config stays portable and a
    /// full command-line SwiftLint elsewhere will still honor it — it only signals
    /// that *this* edition won't check it, so the UI can say so honestly.
    public func isUnavailableForLinting(capabilities: Set<AppCapability>) -> Bool {
        usesSourceKit && !capabilities.contains(.sourceKitRules)
    }

    /// Why this app never reports this rule's violations, or nil when its linting does.
    ///
    /// Two kinds of rule lint clean here whatever the code holds: an analyzer rule, which
    /// only `swiftlint analyze` runs, in every edition; and a SourceKit rule in an edition
    /// without SourceKit (see ``isUnavailableForLinting(capabilities:)``). Either can still be
    /// written to `.swiftlint.yml`; the reason lets the UI say why this app won't check it.
    /// Analyzer comes first, as in the impact simulator, since it holds in every edition.
    public func notLintedReason(capabilities: Set<AppCapability>) -> UnmeasurableReason? {
        if isAnalyzer {
            return .analyzerRule
        }
        if isUnavailableForLinting(capabilities: capabilities) {
            return .sourceKitUnavailable
        }
        return nil
    }
}
