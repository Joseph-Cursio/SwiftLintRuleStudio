//
//  LinkedConfigPath.swift
//  SwiftLintRuleStudio
//

import Foundation

/// The file a local `parent_config` or `child_config` names, as SwiftLint finds it.
nonisolated enum LinkedConfigPath {
    /// The file at `written`, a path in a config read relative to `folder`.
    ///
    /// SwiftLint fills in each `${NAME}` it has a variable for, anywhere in the path, and leaves any other
    /// as it is, as it does a `$NAME` without braces. It gets the app's own variables, apart from `PWD`,
    /// which is the workspace. Then a path can start with `~/`, for the home folder.
    static func file(
        _ written: String,
        in folder: URL,
        workspaceRoot: URL,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        let (relative, base) = WorkingDirectoryVariable.expand(written, in: folder, workspaceRoot: workspaceRoot)
        var path = relative
        if path.contains("${") {
            for (name, value) in environment.merging(["PWD": workspaceRoot.path], uniquingKeysWith: { $1 }) {
                path = path.replacingOccurrences(of: "${\(name)}", with: value)
            }
        }
        if path.hasPrefix("~/") {
            path = FileManager.default.homeDirectoryForCurrentUser.path + path.dropFirst()
        }
        let file = path.hasPrefix("/") ? URL(fileURLWithPath: path) : base.appendingPathComponent(path)
        return file.standardizedFileURL
    }
}
