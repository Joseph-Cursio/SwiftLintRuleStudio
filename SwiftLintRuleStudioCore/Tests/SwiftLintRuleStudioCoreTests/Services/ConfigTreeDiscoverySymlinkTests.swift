//
//  ConfigTreeDiscoverySymlinkTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The configs of a workspace that was opened through a symlink
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
final class ConfigTreeDiscoverySymlinkTests {
    private let base: URL

    init() throws {
        base = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConfigTreeSymlinks-\(UUID().uuidString)", isDirectory: true)
        try write("parent_config: ../../team.yml\nexcluded: [Sub/Generated]\n", to: "real/deep/ws/.swiftlint.yml")
        try write("disabled_rules: [todo]\n", to: "real/deep/ws/Sub/.swiftlint.yml")
        try write("opt_in_rules: [empty_count]\n", to: "real/team.yml")
    }

    deinit {
        try? FileManager.default.removeItem(at: base)
    }

    private func write(_ text: String, to path: String) throws {
        let file = base.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    /// The workspace, opened through a symlink at `link` to `target`.
    private func workspace(_ path: String, through link: String, to target: String) throws -> URL {
        let url = base.appendingPathComponent(link)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: base.appendingPathComponent(target))
        return base.appendingPathComponent(path)
    }

    /// `path` is where the user opens it. Its real path has more folders in it, as many, or fewer, or it is the
    /// symlink itself.
    @Test("the tree is the one of the real folder", arguments: [
        ("link/ws", "link", "real/deep"),
        ("one/link/ws", "one/link", "real/deep"),
        ("one/two/three/link/ws", "one/two/three/link", "real/deep"),
        ("one/link", "one/link", "real/deep/ws"),
    ])
    func openedThroughSymlink(path: String, link: String, target: String) throws {
        let workspace = try workspace(path, through: link, to: target)
        let tree = ConfigTreeDiscovery().discover(in: workspace)
        let real = ConfigTreeDiscovery().discover(in: base.appendingPathComponent("real/deep/ws"))

        #expect(tree.configs.map(\.relativePath) == [".swiftlint.yml", "Sub/.swiftlint.yml"])
        #expect(tree.configs.map(\.isRoot) == [true, false])
        #expect(tree.nestedConfigs.first?.parentID == tree.rootConfig?.id)
        #expect(tree.referencedConfigs.map(\.relativePath) == ["../../team.yml"])
        #expect(tree.referencedConfigs.first?.config?.optInRules == ["empty_count"])

        func display(of tree: ConfigTree) throws -> String {
            let folder = try #require(tree.nestedConfigs.first).directoryPath
            let resolved = ResolvedConfigurationEngine().resolve(at: folder, in: tree)
            return String(describing: ConfigMapPresenter().display(for: resolved, in: tree))
        }
        #expect(try display(of: tree) == display(of: real))
    }

    @Test("other screens call a file the config pulls in what they call it in the real folder", arguments: [
        ("link/ws", "link", "real/deep"),
        ("one/link", "one/link", "real/deep/ws"),
    ])
    func pulledInFile(path: String, link: String, target: String) throws {
        let config = try workspace(path, through: link, to: target).appendingPathComponent(".swiftlint.yml")
        try write("excluded: [deep/ws/Sub, Other]\nline_length: 90\n", to: "real/team.yml")
        let loaded = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: config)
        #expect(loaded.linkedSettings.around(loaded).excluded == ["Sub", "../../Other", "Sub/Generated"])
        #expect(loaded.linkedSettings.settings(of: "line_length", around: loaded)?.1 == .parentConfig("../../team.yml"))
        try write("opt_in_rules: [", to: "real/team.yml")
        #expect(ConfigTreeDiscovery.problemBeyondRepair(at: config)?.explanation
            == "../../team.yml can't be opened, or isn't valid YAML.")
    }

    @Test("`..` leads out of the real folder on other screens too, when nothing is there")
    func missingFile() throws {
        let config = try workspace("one/link", through: "one/link", to: "real/deep/ws")
            .appendingPathComponent(".swiftlint.yml")
        try write("parent_config: ../far.yml\n", to: "real/deep/ws/.swiftlint.yml")
        try write("disabled_rules: [todo]\n", to: "one/far.yml")
        #expect(try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: config).linkedRules == LinkedRuleLists([]))
        try write("disabled_rules: [", to: "one/far.yml")
        #expect(ConfigTreeDiscovery.problemBeyondRepair(at: config) == nil)

        try write("parent_config: ../far.yml\nchild_config: ../far.yml\n", to: "real/deep/ws/.swiftlint.yml")
        let explanation = try #require(ConfigTreeDiscovery.problemBeyondRepair(at: config)).explanation
        #expect(explanation.contains("../far.yml"))
        #expect(!explanation.contains("one/far.yml"))
    }

    @Test("a path written out through the symlink is another file to SwiftLint", arguments: ["absolute", "variable"])
    func pathThroughSymlink(kind: String) throws {
        let workspace = try workspace("link/ws", through: "link", to: "real/deep")
        let folder = kind == "absolute" ? workspace.path : "${PWD}"
        let config = workspace.appendingPathComponent(".swiftlint.yml")
        try write("parent_config: \(folder)/team.yml\n", to: "real/deep/ws/.swiftlint.yml")
        try write("disabled_rules: [todo]\nchild_config: .swiftlint.yml\n", to: "real/deep/ws/team.yml")
        // It has a second child then: the root config, by its path through the symlink.
        #expect(ConfigTreeDiscovery.problemBeyondRepair(at: config) != nil)
        #expect(!ConfigTreeDiscovery().discover(in: workspace).appliesRootConfiguration)
    }

    @Test("a remote config that couldn't be fetched leaves the root config out there too")
    func failedFetch() throws {
        let workspace = try workspace("link/ws", through: "link", to: "real/deep")
        let address = "https://example.com/team.yml"
        try write("parent_config: \(address)\n", to: "real/deep/ws/.swiftlint.yml")
        let fetches = RemoteConfigFetches()
        fetches.finished(fetches.lintStarts(in: workspace))

        let tree = ConfigTreeDiscovery().discover(in: workspace, failedFetch: fetches.failure(in: workspace))
        #expect(!tree.appliesRootConfiguration)
        #expect(ConfigTreeDiscovery().discover(in: workspace).appliesRootConfiguration)
    }
}
