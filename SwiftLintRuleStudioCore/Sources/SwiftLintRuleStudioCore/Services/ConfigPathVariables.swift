//
//  ConfigPathVariables.swift
//  SwiftLintRuleStudio
//

import Foundation

/// The environment variables in a config's paths.
nonisolated enum ConfigPathVariables {
    /// `path` as SwiftLint reads it, but for a `${PWD}` it starts with, which stays for
    /// ``WorkingDirectoryVariable/expand(_:in:workspaceRoot:)``: in a copy of the workspace that names
    /// the copy.
    ///
    /// SwiftLint fills in each `${NAME}` it has a variable for, anywhere in the path, and leaves any other
    /// as it is, as it does a `$NAME` without braces. It gets the app's own variables, apart from `PWD`,
    /// which is the workspace.
    static func fill(
        _ path: String,
        workspaceRoot: URL,
        environment: @autoclosure () -> [String: String] = ProcessInfo.processInfo.environment
    ) -> String {
        guard path.contains("${") else { return path }
        let start = WorkingDirectoryVariable.starts(path) ? WorkingDirectoryVariable.reference : ""
        let variables = environment().merging(["PWD": workspaceRoot.path]) { $1 }
        return start + variables.reduce(into: String(path.dropFirst(start.count))) { rest, variable in
            rest = rest.replacingOccurrences(of: "${\(variable.key)}", with: variable.value)
        }
    }
}
