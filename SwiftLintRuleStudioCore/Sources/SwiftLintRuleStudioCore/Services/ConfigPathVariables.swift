//
//  ConfigPathVariables.swift
//  SwiftLintRuleStudio
//

import Foundation

/// The environment variables in a config's paths and its other texts.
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
        let rest = String(path.dropFirst(start.count))
        return start + fillEvery(rest, workspacePath: workspaceRoot.path, environment: environment())
    }

    /// `text`, a path or any other in a config, with each variable filled in, a `${PWD}` it starts with too.
    static func fillEvery(
        _ text: String,
        workspacePath: String,
        environment: @autoclosure () -> [String: String] = ProcessInfo.processInfo.environment
    ) -> String {
        guard text.contains("${") else { return text }
        return environment().merging(["PWD": workspacePath]) { $1 }.reduce(into: text) { filled, variable in
            filled = filled.replacingOccurrences(of: "${\(variable.key)}", with: variable.value)
        }
    }

    /// The `excluded` entry `entry` as ``fill(_:workspaceRoot:environment:)`` has it, but absolute when it
    /// starts with `${PWD}` and holds a `..`: it may lead out of the workspace, to something a copy holds
    /// elsewhere, and SwiftLint follows the links on the way.
    static func fillExclusion(_ entry: String, workspaceRoot: URL) -> String {
        let filled = fill(entry, workspaceRoot: workspaceRoot)
        let climbs = filled.split(separator: "/").contains("..")
        guard climbs, WorkingDirectoryVariable.starts(filled) else { return filled }
        return workspaceRoot.path + filled.dropFirst(WorkingDirectoryVariable.reference.count)
    }

    /// Whether `path`, filled in, still names a variable, a `${PWD}` it starts with aside.
    static func remain(in path: String) -> Bool {
        let start = WorkingDirectoryVariable.starts(path) ? WorkingDirectoryVariable.reference.count : 0
        return path.dropFirst(start).contains("${")
    }
}
