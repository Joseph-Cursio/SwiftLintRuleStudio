//
//  LinkedConfigPath.swift
//  SwiftLintRuleStudio
//

import Foundation

/// The file a local `parent_config` or `child_config` names, as SwiftLint finds it.
nonisolated enum LinkedConfigPath {
    /// The file at `written`, a path in a config read relative to `folder`.
    ///
    /// SwiftLint fills in the environment variables first (``ConfigPathVariables``). Then a path can start
    /// with `~/`, for the home folder. A config's `baseline` is read the same way.
    static func file(
        _ written: String,
        in folder: URL,
        workspaceRoot: URL,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        let filled = ConfigPathVariables.fill(written, workspaceRoot: workspaceRoot, environment: environment)
        var (path, base) = WorkingDirectoryVariable.expand(filled, in: folder, workspaceRoot: workspaceRoot)
        if path.hasPrefix("~/") {
            path = FileManager.default.homeDirectoryForCurrentUser.path + path.dropFirst()
        }
        let file = path.hasPrefix("/") ? URL(fileURLWithPath: path) : base.appendingPathComponent(path)
        return file.standardizedFileURL
    }
}
