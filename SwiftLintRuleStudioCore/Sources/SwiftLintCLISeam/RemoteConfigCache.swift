//
//  RemoteConfigCache.swift
//  SwiftLintRuleStudio
//

import Foundation

/// SwiftLint's own copies of the remote configs a workspace names.
public enum RemoteConfigCache {
    /// Where SwiftLint keeps its copy of the remote config at `reference`, which it
    /// fetches whenever it lints in `workspaceRoot` and falls back to when it can't
    /// (`Configuration.FileGraph.FilePath`'s remote config cache).
    public static func url(for reference: String, in workspaceRoot: URL) -> URL {
        var name = reference
        for character in [":", "<", ">", "\"", "/", "\\", "|", "?", "*"] {
            name = name.replacingOccurrences(of: character, with: "_")
        }
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return workspaceRoot
            .appendingPathComponent(".swiftlint/RemoteConfigCache/v1", isDirectory: true)
            .appendingPathComponent(name + ".yml")
    }
}
