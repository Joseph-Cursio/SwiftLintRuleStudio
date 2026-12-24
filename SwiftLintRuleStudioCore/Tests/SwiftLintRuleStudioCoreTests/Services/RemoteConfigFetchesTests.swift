//
//  RemoteConfigFetchesTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  What the app knows of the remote configs SwiftLint couldn't fetch
//

import Foundation
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
final class RemoteConfigFetchesTests {
    private static let parent = "https://example.com/parent.yml"
    private static let child = "https://example.com/child.yml"

    private let fetches = RemoteConfigFetches()
    private let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("RemoteConfigFetches-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func write(_ text: String, to name: String = ".swiftlint.yml") throws {
        try text.write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    /// Leaves the copy SwiftLint makes of the config it fetches from `address`.
    private func fetch(_ address: String, _ yaml: String = "") throws {
        let copy = ConfigTreeDiscovery.remoteConfigCacheURL(for: address, in: folder)
        try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try yaml.write(to: copy, atomically: true, encoding: .utf8)
    }

    /// The address that a lint, during which `change` happens, couldn't fetch.
    @discardableResult
    private func failure(during change: () throws -> Void = { /* Nothing changes. */ }) throws -> String? {
        let lint = fetches.lintStarts(in: folder)
        try change()
        fetches.finished(lint)
        return fetches.failure(in: folder)
    }

    private var explanation: String? {
        ConfigTreeDiscovery.problemBeyondRepair(
            at: folder.appendingPathComponent(".swiftlint.yml"),
            failedFetch: fetches.failure(in: folder)
        )?.explanation
    }

    @Test("SwiftLint tries the child first, and stops at the first it can't fetch")
    func firstOfTwo() throws {
        try write("parent_config: \(Self.parent)\nchild_config: \(Self.child)\n")
        #expect(fetches.failure(in: folder) == nil)
        #expect(try failure() == Self.child)
        #expect(try failure { try fetch(Self.child) } == Self.parent)
        #expect(try failure { try fetch(Self.parent) } == nil)
    }

    @Test("one that a fetched config names can fail too")
    func namedByRemote() throws {
        try write("parent_config: \(Self.parent)\n")
        let grandparent = "https://example.com/grandparent.yml"
        #expect(try failure { try fetch(Self.parent, "parent_config: \(grandparent)\n") } == grandparent)
        #expect(explanation?.contains("couldn't fetch \(grandparent) when") == true)
    }

    @Test("nothing is known when a file that names one changed meanwhile", arguments: [".swiftlint.yml", "base.yml"])
    func changedMeanwhile(name: String) throws {
        try write("child_config: base.yml\n")
        try write("disabled_rules: [todo]\n", to: "base.yml")
        #expect(try failure { try write("child_config: \(Self.child)\n", to: name) } == nil)
        #expect(try failure() == Self.child)
    }

    @Test("the reason goes away with the address, or once there is a copy")
    func outdated() throws {
        try write("child_config: \(Self.child)\n")
        try failure()
        #expect(explanation == "SwiftLint couldn't fetch \(Self.child) when it last linted here, or couldn't save it, "
            + "and has no copy from before.")
        try write("child_config: \(Self.parent)\n")
        #expect(explanation == nil)
        try write("child_config: \(Self.child)\n")
        try fetch(Self.child)
        #expect(explanation == nil)
    }

    @Test("a reason that needs the file changed comes before it")
    func otherReasonFirst() throws {
        try write("child_config: base.yml\nparent_config: \(Self.parent)\n")
        try write("only_rules: [todo]\ndisabled_rules: [todo]\n", to: "base.yml")
        try failure()
        #expect(explanation == "base.yml has `only_rules` together with `opt_in_rules` or `disabled_rules`.")
    }

    @Test("nothing is known of one that SwiftLint didn't get to, for what is in a file before it", arguments: [
        "line_length: [", "parent_config: https://example.com/other.yml\n",
    ])
    func notTried(base: String) throws {
        try write("child_config: base.yml\nparent_config: \(Self.parent)\n")
        try write(base, to: "base.yml")
        #expect(try failure() == nil)
        #expect(explanation?.contains("couldn't fetch") == false)

        try write("disabled_rules: [todo]\n", to: "base.yml")
        #expect(explanation == nil)
    }

    @Test("nor for what is in a remote config before it", arguments: ["line_length: [", "child_config: local.yml\n"])
    func notTriedAfterRemote(remote: String) throws {
        try write("child_config: \(Self.child)\nparent_config: \(Self.parent)\n")
        #expect(try failure { try fetch(Self.child, remote) } == nil)
        try write("parent_config: \(Self.parent)\n")
        #expect(explanation == nil)
    }

    @Test("the copy of another address doesn't stand in for an invalid one")
    func invalidAddress() throws {
        try write("child_config: http://127.0.0.1:80:d/child.yml\n")
        #expect(try failure { try fetch("http://127.0.0.1:80/d/child.yml") } == "http://127.0.0.1:80:d/child.yml")
        #expect(explanation?.contains("couldn't fetch http://127.0.0.1:80:d/child.yml when") == true)
    }

    @Test("the address is given as the config has it, since a variable may hold a token")
    func variable() throws {
        let user = try #require(ProcessInfo.processInfo.environment["USER"])
        try write("child_config: https://example.com/${USER}/child.yml\n")
        #expect(try failure() == "https://example.com/\(user)/child.yml")
        #expect(explanation?.contains("couldn't fetch https://example.com/${USER}/child.yml when") == true)
    }

    @Test("a change during the lint that leaves the address as it was changes nothing")
    func otherChangeMeanwhile() throws {
        try write("child_config: \(Self.child)\n")
        #expect(try failure { try write("child_config: \(Self.child)\ndisabled_rules: [todo]\n") } == Self.child)
    }

    @Test("each workspace has its own")
    func perWorkspace() throws {
        try write("child_config: \(Self.child)\n")
        try failure()
        #expect(fetches.failure(in: folder.appendingPathComponent("Other")) == nil)
    }

    @Test("the config's own clashing lists don't hide it, as SwiftLint fetches all the same")
    func ownListsClash() throws {
        try write("child_config: \(Self.child)\nonly_rules: [todo]\ndisabled_rules: [todo]\n")
        #expect(explanation == nil)
        try failure()
        #expect(explanation?.contains("couldn't fetch \(Self.child) when") == true)
    }

    @Test("a lint that fails says so only if its error names the address")
    func failedLint() throws {
        try write("child_config: \(Self.child)\n")
        let lint = fetches.lintStarts(in: folder)
        fetches.failed(lint, with: SwiftLintError.executionFailed(message: "No lintable files found"))
        #expect(fetches.failure(in: folder) == nil)
        let message = "Unable to load remote config from \"\(Self.child)\". No lintable files found"
        fetches.failed(lint, with: SwiftLintError.executionFailed(message: message))
        #expect(fetches.failure(in: folder) == Self.child)
    }

    @Test("an analysis finds out, unless SwiftLint fails or another analysis takes its place")
    func analysis() async throws {
        try write("child_config: \(Self.child)\ndisabled_rules: [todo]\n")
        let swiftLint = MockSwiftLintCLIActor()
        let analyzer = WorkspaceAnalyzer(
            swiftLintCLI: swiftLint,
            violationStorage: try ViolationStorageActor(useInMemory: true),
            remoteConfigFetches: fetches
        )
        let workspace = Workspace(path: folder)
        await swiftLint.setLintCommandHandler { _, _ in throw CocoaError(.fileReadUnknown) }
        _ = try? await analyzer.analyze(workspace: workspace)
        #expect(fetches.failure(in: folder) == nil)

        await swiftLint.setLintCommandHandler { _, _ in
            await analyzer.cancelAnalysis()
            return Data("[]".utf8)
        }
        _ = try? await analyzer.analyze(workspace: workspace)
        #expect(fetches.failure(in: folder) == nil)

        await swiftLint.setLintCommandHandler { _, _ in Data("[]".utf8) }
        _ = try await analyzer.analyze(workspace: workspace)
        #expect(fetches.failure(in: folder) == Self.child)
    }
}
