//
//  RemoteConfigFetches.swift
//  SwiftLintRuleStudio
//
//  Which remote configs SwiftLint couldn't fetch
//

import Foundation

/// The remote `parent_config` or `child_config` that SwiftLint couldn't fetch when the app last analyzed each
/// workspace.
///
/// SwiftLint leaves a copy of each one it fetches in the workspace, and goes by an earlier copy when it can't. With
/// neither, it ignores the whole root configuration. On disk that looks like a workspace it has never linted, so what
/// tells the two apart is a lint that has finished since. This lasts until the app quits. The next analysis finds out
/// again.
public final class RemoteConfigFetches {
    /// A lint under way, from ``lintStarts(in:)``.
    struct Lint {
        let workspaceRoot: URL
        /// The local files that say what SwiftLint has to fetch, by path.
        let sources: [String: Data]
        /// See ``RootConfigGraph/remoteWithoutCopy``.
        let remoteWithoutCopy: String?
    }

    /// The address that couldn't be fetched, by the workspace's path.
    private var failures: [String: String] = [:]

    /// Knows of no failure yet.
    public init() {
        // The class is public, so it needs one that is.
    }

    /// The address SwiftLint couldn't fetch when it last linted in `workspaceRoot`, with its variables filled in: one
    /// may hold a token. It counts only as long as there is no copy, which ``RootConfigGraph`` checks.
    public func failure(in workspaceRoot: URL) -> String? {
        failures[Self.key(for: workspaceRoot)]
    }

    /// Runs `lint`, a lint in `workspaceRoot`, and records what it couldn't fetch before anyone hears of the result. A
    /// lint that was cancelled records nothing.
    func recording<Report>(in workspaceRoot: URL, _ lint: () async throws -> Report) async throws -> Report {
        let started = lintStarts(in: workspaceRoot)
        do {
            let report = try await lint()
            try Task.checkCancellation()
            finished(started)
            return report
        } catch {
            if !Task.isCancelled { failed(started, with: error) }
            throw error
        }
    }

    /// Call this before a lint.
    func lintStarts(in workspaceRoot: URL) -> Lint {
        let graph = Self.graph(in: workspaceRoot)
        return Lint(
            workspaceRoot: workspaceRoot,
            sources: Self.sources(of: graph),
            remoteWithoutCopy: graph.remoteWithoutCopy
        )
    }

    /// Call this once `lint` has finished.
    ///
    /// SwiftLint stops at the first remote config it can't fetch, so only that one is known to have failed. When a file
    /// changed during the lint, SwiftLint may have gone by what it held before, so nothing is known unless that one is
    /// the same either way.
    func finished(_ lint: Lint) {
        let graph = Self.graph(in: lint.workspaceRoot)
        let isKnown = graph.remoteWithoutCopy == lint.remoteWithoutCopy || Self.sources(of: graph) == lint.sources
        failures[Self.key(for: lint.workspaceRoot)] = isKnown ? graph.remoteWithoutCopy : nil
    }

    /// Call this once `lint` has failed. That says nothing about fetching, unless the error names the address: with its
    /// default configuration, SwiftLint may find no file to lint.
    func failed(_ lint: Lint, with error: any Error) {
        guard let address = lint.remoteWithoutCopy, error.localizedDescription.contains(address) else { return }
        finished(lint)
    }

    /// The workspace's `.swiftlint.yml` and the local files it pulls in, by path, with what each holds. A file that
    /// isn't there is left out.
    static func localSources(in workspaceRoot: URL) -> [String: Data] {
        sources(of: graph(in: workspaceRoot))
    }

    private static func key(for workspaceRoot: URL) -> String {
        workspaceRoot.standardizedFileURL.path
    }

    private static func graph(in workspaceRoot: URL) -> RootConfigGraph {
        let configPath = workspaceRoot.appendingPathComponent(ConfigTreeDiscovery.configFileName)
        return RootConfigGraph(
            of: RootConfigGraph.links(in: configPath),
            at: configPath,
            workspaceRoot: workspaceRoot
        )
    }

    private static func sources(of graph: RootConfigGraph) -> [String: Data] {
        let files = [graph.configPath] + graph.files
        return Dictionary(
            files.compactMap { file in (try? Data(contentsOf: file)).map { (file.path, $0) } }
        ) { first, _ in first }
    }
}
