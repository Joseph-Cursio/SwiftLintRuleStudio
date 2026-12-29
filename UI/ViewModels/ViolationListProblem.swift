//
//  ViolationListProblem.swift
//  SwiftLintRuleStudio
//
//  Why the Violations list is out of date, or empty though the project may not be clean.
//

import Foundation

enum ViolationListProblem: Equatable {
    /// SwiftLint didn't finish, or what it found couldn't be stored. The list is an earlier analysis's.
    case analysisFailed(String)
    /// The stored violations couldn't be read, so there is nothing to list.
    case unreadable(String)

    var title: String {
        switch self {
        case .analysisFailed: "The last analysis failed"
        case .unreadable: "The violations can't be read"
        }
    }

    /// The error's own description, without the line that SwiftLint prints for each file before it.
    var reason: String {
        switch self {
        case .analysisFailed(let description):
            let progress = /(?m)Linting (Swift files (in|at) .*|'.*' \(\d+\/\d+\))$/
            let lines = description
                .replacing(progress, with: "")
                .split(separator: "\n")
                .filter { !$0.allSatisfy(\.isWhitespace) }
            return lines.isEmpty ? description : lines.joined(separator: "\n")

        case .unreadable(let description):
            return description
        }
    }
}
