//
//  RootConfigAppliedAloneTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A workspace under `/private`, as the temporary folder is, or opened through a symlink: when SwiftLint drops the root
//  configuration there for a config the root pulls in, it still applies the root config by itself (issues 306 and 349).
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
            #expect(problem?.rootAloneCause == .underPrivate)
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

    /// `opened` is where the user opens the workspace at `Real/App`: through a symlink, or in lower case.
    @Test("so it does in one opened by another path than its real one", arguments: ["Link/App", "App", "real/app"])
    func throughSymlink(opened: String) throws {
        try withWorkspace([
            "Real/App/.swiftlint.yml": "parent_config: base.yml\ndisabled_rules: [todo]\nexcluded: [Pods]\n",
            "Real/App/base.yml": "a: [\n",
        ], in: .cachesDirectory) { folder in
            let links = [("Link", "Real"), ("App", "Real/App")]
            for (link, target) in links {
                try FileManager.default.createSymbolicLink(
                    at: folder.appendingPathComponent(link),
                    withDestinationURL: folder.appendingPathComponent(target)
                )
            }
            let workspace = folder.appendingPathComponent(opened)
            // On a disk that tells upper and lower case apart, there is nothing at the last one.
            guard FileManager.default.fileExists(atPath: workspace.path) else { return }
            let tree = ConfigTreeDiscovery().discover(in: workspace)
            #expect(tree.appliesRootConfigAlone)
            let display = display(at: "", in: tree)
            #expect(display.layerChainLabels == ["base.yml (not in effect)", "root"])
            #expect(display.ruleRows.map(\.id) == ["todo"])
            #expect(display.ignoredRootNotice == "SwiftLint can't read base.yml, so it ignores parent_config and "
                + "child_config in the root config. The project was opened by a path that isn't its real one, such as "
                + "through a symlink. That way, " + Self.goesBy)
            let config = workspace.appendingPathComponent(".swiftlint.yml")
            #expect(ConfigTreeDiscovery.problemBeyondRepair(at: config)?.rootAloneCause == .openedByAnotherPath)
            try "parent_config: .swiftlint.yml\n"
                .write(to: workspace.appendingPathComponent("base.yml"), atomically: true, encoding: .utf8)
            #expect(ConfigTreeDiscovery.problemBeyondRepair(at: config)?.rootAloneCause == .openedByAnotherPath)

            let real = ConfigTreeDiscovery().discover(in: folder.appendingPathComponent("Real/App"))
            #expect(!real.appliesRootConfigAlone)
        }
    }

    @Test("the text is about some runs where SwiftLint drops the configuration on those only")
    func throughSymlinkOnSomeRuns() {
        #expect(RootConfigAloneCause.openedByAnotherPath.explanation(onEveryRun: false) == "The project was opened by "
            + "a path that isn't its real one, such as through a symlink. On those runs, " + Self.goesBy)
    }

    @Test("a path with an accent in it is the real one, however the letter is stored")
    func accentedPath() throws {
        for name in ["Caf\u{E9}", "Cafe\u{301}"] {
            try withWorkspace([:], in: .cachesDirectory) { folder in
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                #expect(mkdir(folder.path + "/" + name, 0o777) == 0)
                let workspace = folder.appendingPathComponent(name, isDirectory: true)
                for (file, text) in [(".swiftlint.yml", "parent_config: base.yml\n"), ("base.yml", "a: [\n")] {
                    try text.write(to: workspace.appendingPathComponent(file), atomically: true, encoding: .utf8)
                }
                let tree = ConfigTreeDiscovery().discover(in: workspace)
                #expect(!tree.appliesRootConfiguration)
                #expect(!tree.appliesRootConfigAlone)
            }
        }
    }

    @Test("it doesn't elsewhere, nor where the configuration is used")
    func elsewhere() throws {
        let files = [".swiftlint.yml": "parent_config: base.yml\n", "base.yml": "a: [\n"]
        try withWorkspace(files, in: .cachesDirectory) { workspace in
            #expect(!ConfigTreeDiscovery().discover(in: workspace).appliesRootConfigAlone)
            let config = workspace.appendingPathComponent(".swiftlint.yml")
            let problem = try #require(ConfigTreeDiscovery.problemBeyondRepair(at: config))
            #expect(problem.rootAloneCause == nil)
        }
        try withWorkspace(files.merging(["base.yml": ""]) { $1 }) { workspace in
            let tree = ConfigTreeDiscovery().discover(in: workspace)
            #expect(tree.appliesRootConfiguration)
            #expect(!tree.appliesRootConfigAlone)
            #expect(display(at: "", in: tree).ignoredRootNotice == nil)
        }
    }
}
