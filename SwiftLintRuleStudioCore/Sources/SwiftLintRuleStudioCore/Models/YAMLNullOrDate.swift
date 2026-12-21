//
//  YAMLNullOrDate.swift
//  SwiftLintRuleStudio
//
//  A value in a configuration that YAML reads as nothing or as a date.
//

import Yams

/// A null (`~`, or nothing at all) or an unquoted date (`2020-01-01`) in a configuration.
///
/// Neither is text to SwiftLint, which ignores a whole list with one in it, so neither may pass for
/// text here. Saved as text it would be quoted, and SwiftLint would then read the list.
nonisolated enum YAMLNullOrDate: Hashable, Sendable, CustomStringConvertible, ScalarRepresentable {
    case null
    /// A date, as written.
    case date(String)

    var description: String {
        switch self {
        case .null: "null"
        case .date(let text): text
        }
    }

    func represented() -> Node.Scalar {
        switch self {
        case .null: Node.Scalar(description, Tag(.null))
        case .date: Node.Scalar(description, Tag(.timestamp))
        }
    }
}
