//
//  InvalidYAMLError.swift
//  SwiftLintRuleStudio
//
//  What is wrong with a text that isn't YAML, and where.
//

import Foundation
import Yams

/// Text that isn't YAML. It says what `YamlError` does, in one line. Yams gives its own `localizedDescription` no text,
/// only a number, and quotes the YAML over several lines in its `description`.
public struct InvalidYAMLError: LocalizedError, CustomStringConvertible {
    public let description: String

    public var errorDescription: String? { description }

    init(_ error: YamlError) {
        description = switch error {
        // Such as "expected a single document in the stream", "but found another document".
        case let .composer(context?, problem, mark, _):
            "\(context.text), \(problem) at \(Self.place(mark))"

        case let .scanner(context, problem, mark, _),
             let .parser(context, problem, mark, _),
             let .composer(context, problem, mark, _):
            "\(problem) at \(Self.place(mark))" + Self.surroundings(context, of: mark)

        case let .reader(problem, offset, _, yaml):
            problem + (offset.map { " at \(Self.place(ofCharacter: $0, in: yaml))" } ?? "")

        case let .duplicatedKeysInMapping(duplicates, context):
            Self.repeated(duplicates, firstAt: context.mark)

        default:
            String(describing: error)
        }
    }

    /// `mark` is where the first of `keys` is.
    private static func repeated(_ keys: [String], firstAt mark: Mark) -> String {
        let named = keys.map { "more than one \($0.debugDescription)" }
        let first = "\(named.first ?? "a repeated key") in the same mapping, the first at \(place(mark))"
        return ([first] + named.dropFirst()).joined(separator: ", and ")
    }

    private static func place(_ mark: Mark) -> String {
        "line \(mark.line), column \(mark.column)"
    }

    private static func place(ofCharacter offset: Int, in yaml: String) -> String {
        let lines = yaml.prefix(offset).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        return "line \(lines.count), column \((lines.last?.count ?? 0) + 1)"
    }

    /// What was being read, such as "while parsing a flow sequence", and where it starts if that is elsewhere.
    private static func surroundings(_ context: YamlError.Context?, of mark: Mark) -> String {
        guard let context else { return "" }
        let isElsewhere = (context.mark.line, context.mark.column) != (mark.line, mark.column)
        return ", \(context.text)" + (isElsewhere ? " from \(place(context.mark))" : "")
    }
}
