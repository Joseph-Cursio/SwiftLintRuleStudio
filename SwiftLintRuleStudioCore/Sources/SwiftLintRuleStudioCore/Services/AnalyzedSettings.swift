//
//  AnalyzedSettings.swift
//  SwiftLintRuleStudio
//
//  Whether an analysis under way goes by the settings a workspace has now
//

import Foundation

/// The workspace's `.swiftlint.yml` and the local files it pulls in, as they were when an analysis started.
///
/// A config in a folder below the workspace's isn't among them, since finding those takes a walk through the whole
/// workspace. The app doesn't write to those.
struct AnalyzedSettings {
    private let rootConfig: String
    private let contents: [String: Data]

    init(of workspaceRoot: URL) {
        rootConfig = workspaceRoot.appendingPathComponent(ConfigTreeDiscovery.configFileName).path
        contents = RemoteConfigFetches.localSources(in: workspaceRoot)
    }

    /// Whether each of the files still says what it did. A file that is new doesn't count: another one would have to
    /// name it, unless it is the copy SwiftLint makes of a remote config, which it does during the analysis itself.
    var areCurrent: Bool {
        guard Self.read(rootConfig) == contents[rootConfig] else { return false }
        return contents.allSatisfy { Self.read($0.key) == $0.value }
    }

    private static func read(_ path: String) -> Data? {
        try? Data(contentsOf: URL(fileURLWithPath: path))
    }
}
