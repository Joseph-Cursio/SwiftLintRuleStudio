//
//  RootConfigAppliedAloneTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A workspace under `/private`, as the temporary folder is: when SwiftLint drops the root configuration there for a
//  config the root pulls in, it still applies the root config by itself (issue 306).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct RootConfigAppliedAloneTests {
    private static let explanation = "The project is under /private, where temporary folders are. There, " + goesBy
    private static let goesBy = "where SwiftLint can still lint, it goes by the rules and their settings in the "
        + "project's own .swiftlint.yml, but by nothing else in it, such as excluded and included, and not in a "
        + "folder that has a .swiftlint.yml of its own."

    private func withWorkspace(
        _ files: [String: String],
        in place: URL = FileManager.default.temporaryDirectory,
        _ body: (URL) throws -> Void
    ) throws {
        let workspace = place.appendingPathComponent("RootConfigAppliedAlone-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: workspace) }
        for (path, content) in files {
            let file = workspace.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try content.write(to: file, atomically: true, encoding: .utf8)
        }
        try body(workspace)
    }

    private func display(at folder: String, in tree: ConfigTree) -> ResolvedConfigDisplay {
        let directory = folder.isEmpty ? tree.workspaceRoot : tree.workspaceRoot.appendingPathComponent(folder)
        return ConfigMapPresenter().display(
            for: ResolvedConfigurationEngine().resolve(at: directory, in: tree),
            in: tree
        )
    }

    @Test("the root config is in effect without those it pulls in, but not its excluded, included and reporter")
    func appliesTheRootConfig() throws {
        try withWorkspace([
            ".swiftlint.yml": "parent_config: base.yml\ndisabled_rules: [todo]\nexcluded: [Pods]\n"
                + "included: [Sources]\nreporter: json\n",
            "base.yml": "disabled_rules: [force_cast\n",
            "Sub/.swiftlint.yml": "disabled_rules: [force_try]\n",
        ]) { workspace in
            let tree = ConfigTreeDiscovery().discover(in: workspace)
            #expect(!tree.appliesRootConfiguration)
            #expect(tree.appliesRootConfigAlone)
            #expect(ConfigMapPresenter().treeRows(for: tree).map(\.isNotInEffect) == [false, false])

            let resolved = ResolvedConfigurationEngine().resolve(at: workspace, in: tree)
            #expect(resolved.excluded.isEmpty)
            #expect(resolved.included.isEmpty)
            #expect(resolved.reporter == nil)

            let atSources = display(at: "Sources", in: tree)
            #expect(atSources.layerChainLabels == ["base.yml (not in effect)", "root"])
            #expect(atSources.ruleRows.map(\.id) == ["todo"])
            #expect(atSources.inheritsNotice == "No config in this folder — it inherits from root.")
            #expect(atSources.ignoredRootNotice == "SwiftLint can't read base.yml, so it ignores parent_config and "
                + "child_config in the root config. " + Self.explanation)

            // The nearest config is the only one that applies.
            let atSub = display(at: "Sub", in: tree)
            #expect(atSub.layerChainLabels == ["base.yml (not in effect)", "root (not in effect)", "Sub"])
            #expect(atSub.ruleRows.map(\.id) == ["force_try"])
        }
    }

    @Test("a refused configuration gives its reason, and the banner's problem says that the file still counts")
    func refusedConfiguration() throws {
        try withWorkspace([
            ".swiftlint.yml": "parent_config: base.yml\n",
            "base.yml": "parent_config: .swiftlint.yml\n",
        ]) { workspace in
            let tree = ConfigTreeDiscovery().discover(in: workspace)
            #expect(display(at: "", in: tree).ignoredRootNotice == "SwiftLint ignores parent_config and "
                + "child_config in the root config. .swiftlint.yml and base.yml pull each other in, in a circle, with "
                + "parent_config or child_config. " + Self.explanation)
            let config = workspace.appendingPathComponent(".swiftlint.yml")
            let problem = ConfigTreeDiscovery.problemBeyondRepair(at: config)
            #expect(problem?.dropsOnEveryRun == true)
            #expect(problem?.appliesRootConfigAlone == true)
        }
    }

    @Test("where SwiftLint drops the configuration on some runs, the notice is about those")
    func refusedOnSomeRuns() throws {
        try withWorkspace([
            ".swiftlint.yml": "child_config: one.yml\nexcluded: [Generated]\n",
            "one.yml": "child_config: two.yml\n",
            "two.yml": "child_config: three.yml\n",
            "three.yml": "parent_config: two.yml\n",
        ]) { workspace in
            let tree = ConfigTreeDiscovery().discover(in: workspace)
            #expect(tree.appliesRootConfiguration)
            let notice = try #require(display(at: "", in: tree).ignoredRootNotice)
            #expect(notice.hasPrefix("SwiftLint ignores parent_config and child_config in the root "
                + "config on some runs. "))
            #expect(notice.hasSuffix(" where temporary folders are. On those runs, " + Self.goesBy))
        }
    }

    @Test("SwiftLint stops at a root config with something wrong in it, so that one isn't in effect", arguments: [
        "only_rules: [todo]\ndisabled_rules: [force_cast]\n",
        "identifier_name: warning\nvariable_name: error\n",
        "disabled_rules: [todo\n",
    ])
    func rootConfigAtFault(root: String) throws {
        for pulledIn in ["", "parent_config: base.yml\n"] {
            try withWorkspace([".swiftlint.yml": pulledIn + root, "base.yml": "a: [\n"]) { workspace in
                let tree = ConfigTreeDiscovery().discover(in: workspace)
                #expect(!tree.appliesRootConfiguration)
                #expect(!tree.appliesRootConfigAlone)
                #expect(ConfigMapPresenter().treeRows(for: tree).map(\.isNotInEffect) == [true])
            }
        }
    }

    @Test("it doesn't elsewhere, nor where the configuration is used")
    func elsewhere() throws {
        let files = [".swiftlint.yml": "parent_config: base.yml\n", "base.yml": "a: [\n"]
        try withWorkspace(files, in: .cachesDirectory) { workspace in
            #expect(!ConfigTreeDiscovery().discover(in: workspace).appliesRootConfigAlone)
            let config = workspace.appendingPathComponent(".swiftlint.yml")
            #expect(ConfigTreeDiscovery.problemBeyondRepair(at: config)?.appliesRootConfigAlone == false)
        }
        try withWorkspace(files.merging(["base.yml": ""]) { $1 }) { workspace in
            let tree = ConfigTreeDiscovery().discover(in: workspace)
            #expect(tree.appliesRootConfiguration)
            #expect(!tree.appliesRootConfigAlone)
            #expect(display(at: "", in: tree).ignoredRootNotice == nil)
        }
    }
}
