//
//  ChangeLine.swift
//  SwiftLintRuleStudio
//
//  One line about a change, which knows the words from what the configuration says
//

/// A line such as "Now excluded: Pods". What is interpolated into it, here `Pods`, counts as a value from the
/// configuration, which the pull request comment has to show as it is written there.
///
/// Two lines that read the same are the same.
public struct ChangeLine: Hashable, Sendable, ExpressibleByStringInterpolation {
    enum Part: Sendable {
        case words(String)
        case value(String)

        var text: String {
            switch self {
            case .words(let text), .value(let text):
                return text
            }
        }
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        var parts: [Part] = []

        public init(literalCapacity _: Int, interpolationCount: Int) {
            parts.reserveCapacity(interpolationCount * 2 + 1)
        }

        public mutating func appendLiteral(_ literal: String) {
            if !literal.isEmpty { parts.append(.words(literal)) }
        }

        public mutating func appendInterpolation(_ value: some CustomStringConvertible) {
            parts.append(.value(value.description))
        }

        /// Reads as `ConfigChangeSummary.listed(paths)`, with each path a value of its own.
        public mutating func appendInterpolation(paths: [String]) {
            for (index, path) in paths.enumerated() {
                if index > 0 { appendLiteral(", ") }
                appendInterpolation(ConfigChangeSummary.listed([path]))
            }
        }
    }

    let parts: [Part]

    /// The line as the app shows it.
    public var text: String { parts.map(\.text).joined() }

    public init(stringLiteral value: String) {
        parts = [.words(value)]
    }

    public init(stringInterpolation: StringInterpolation) {
        parts = stringInterpolation.parts
    }

    private init(parts: [Part]) {
        self.parts = parts
    }

    public static func + (lhs: Self, rhs: Self) -> Self {
        Self(parts: lhs.parts + rhs.parts)
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.text == rhs.text
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(text)
    }
}
