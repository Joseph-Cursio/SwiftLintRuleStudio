//
//  MirrorExclusionScopeTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A mirror's scope takes the `excluded` entries SwiftLint merges away out of its reckoning, and
//  refuses those it can't place.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct MirrorExclusionScopeTests {

    private func makeWorkspace(
        _ config: String,
        in folder: String = "ws",
        underPrivate: Bool = true
    ) throws -> (base: URL, workspace: URL) {
        let base = PrivateLoop.makeBase(underPrivate: underPrivate)
        let workspace = base.appendingPathComponent(folder, isDirectory: true)
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        try config.write(to: workspace.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8)
        return (base, workspace)
    }

    private func scope(of workspace: URL) throws -> MirrorScope {
        try MirrorScope.make(workspaceRoot: workspace, rootConfig: workspace.appendingPathComponent(".swiftlint.yml"))
    }

    @Test("a parent's exclusion of a folder its child includes keeps nothing out, except in /tmp and /var",
          arguments: [false, true])
    func mergedAway(underPrivate: Bool) throws {
        let (base, workspace) = try makeWorkspace(
            "parent_config: ../parent.yml\nincluded:\n  - Sources\n  - Packages/Kit\nexcluded:\n  - Nope\n",
            underPrivate: underPrivate
        )
        defer { try? FileManager.default.removeItem(at: base) }
        try "excluded:\n  - ws/Packages/Kit\n".write(
            to: base.appendingPathComponent("parent.yml"), atomically: true, encoding: .utf8
        )

        let merged = try scope(of: workspace)
        #expect(merged.exclusions.excludes(merged.workspaceRoot + "/Packages/Kit/loop") == underPrivate)
        #expect(merged.exclusions.excludes(merged.workspaceRoot + "/Nope"))
        #expect(merged.reach == .everyLink)

        // With nothing else excluded, SwiftLint then lists files as it does with no exclusions.
        try "parent_config: ../parent.yml\nincluded:\n  - Sources\n  - Packages/Kit\n".write(
            to: workspace.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8
        )
        let reach = MirrorLinkReach.towardIncluded([["Sources"], ["Packages", "Kit"]])
        #expect(try scope(of: workspace).reach == (underPrivate ? .everyLink : reach))
    }

    @Test("a child config's exclusion of a folder its parent includes drops that entry, except in /tmp and /var",
          arguments: [false, true])
    func childExcludesParentsEntry(underPrivate: Bool) throws {
        let (base, workspace) = try makeWorkspace(
            "child_config: child.yml\nincluded:\n  - Sources\n  - Generated\n",
            underPrivate: underPrivate
        )
        defer { try? FileManager.default.removeItem(at: base) }
        try "excluded:\n  - Generated\n".write(
            to: workspace.appendingPathComponent("child.yml"), atomically: true, encoding: .utf8
        )

        #expect(try scope(of: workspace).walkRoots == [["Sources"]] + (underPrivate ? [["Generated"]] : []))
    }

    @Test("`${PWD}/…` names a folder in the workspace: included, it's walked; excluded, it alone is kept out")
    func entriesFromPWD() throws {
        let (base, workspace) = try makeWorkspace("included:\n  - ${PWD}/Sources\nexcluded:\n  - ${PWD}/Gen\n")
        defer { try? FileManager.default.removeItem(at: base) }

        let scope = try scope(of: workspace)
        #expect(scope.walkRoots == [["Sources"]])
        #expect(scope.exclusions.excludes(scope.workspaceRoot + "/Gen"))
        #expect(!scope.exclusions.excludes(scope.workspaceRoot + "/Sources"))
    }

    @Test("the container stands for a folder as far up as an exclusion starts")
    func startsAboveTheHolder() throws {
        let (base, workspace) = try makeWorkspace("excluded:\n  - ../../*/Gen\n")
        defer { try? FileManager.default.removeItem(at: base) }

        let anchor = try scope(of: workspace).anchor
        #expect(workspace.deletingLastPathComponent().path.hasPrefix(anchor + "/"))
    }

    @Test("an exclusion starting too far above the workspace is refused")
    func startsAboveTheAnchor() throws {
        let (base, workspace) = try makeWorkspace("excluded:\n  - \"/*/Gen\"\n", in: "a1/b2/c3/d4/e5/f6/g7/h8/ws")
        defer { try? FileManager.default.removeItem(at: base) }

        let error = #expect(throws: MirrorUnsupportedSetupError.self) { try scope(of: workspace) }
        #expect(error?.reason.contains("starts above") == true)
    }

    @Test("so is one that starts with a wildcard at the top of the disk, which is `/private` for some files alone",
          arguments: ["/**/Gen", "/p*/**/Gen", "../../../../*/Gen"], [false, true])
    func startsAtTheTop(exclusion: String, includesFarFolder: Bool) throws {
        let config = "excluded:\n  - \"\(exclusion)\"\n" + (includesFarFolder ? "included: [., /Users]\n" : "")
        let base = URL(filePath: "/tmp/MirrorExclusionScopeTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        let workspace = base.appending(path: "ws", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: base) }
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        let file = workspace.appending(path: ".swiftlint.yml")
        // In the first config a path outside `/private` leads nowhere.
        try (includesFarFolder ? "child_config: more.yml\n" : config).write(to: file, atomically: true, encoding: .utf8)
        try config.write(to: workspace.appending(path: "more.yml"), atomically: true, encoding: .utf8)

        #expect(throws: MirrorUnsupportedSetupError.self) { try scope(of: workspace.resolvingSymlinksInPath()) }
    }

    @Test("braces are part of a name only where no folder above has a wildcard in its own")
    func bracesBelowWildcard() throws {
        for (holder, isRefused) in [("w*", true), ("w", false)] {
            let (base, workspace) = try makeWorkspace("included: [., \"../{kit,lib}\"]\n", in: holder + "/ws")
            defer { try? FileManager.default.removeItem(at: base) }
            let result = Result { try scope(of: workspace) }
            #expect((try? result.get()) == nil ? isRefused : !isRefused)
        }
    }

    @Test("a workspace in a folder whose path holds `[` is refused when the configuration names paths")
    func bracketsAboveTheWorkspace() throws {
        let (base, workspace) = try makeWorkspace("excluded:\n  - Gen\n", in: "proj[1]/ws")
        defer { try? FileManager.default.removeItem(at: base) }

        let error = #expect(throws: MirrorUnsupportedSetupError.self) { try scope(of: workspace) }
        #expect(error?.reason.contains("holds a `[`") == true)

        try "disabled_rules:\n  - todo\n".write(
            to: workspace.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8
        )
        #expect(throws: Never.self) { try scope(of: workspace) }
    }

    // MARK: - The mirror

    @Test("the mirror's root config names the folder an absolute exclusion names, relative to the lint root")
    func mirrorConfigIsRewritten() throws {
        let (base, workspace) = try makeWorkspace("")
        defer { try? FileManager.default.removeItem(at: base) }
        try "excluded:\n  - \(workspace.resolvingSymlinksInPath().path)/Gen\n".write(
            to: workspace.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8
        )
        try FileManager.default.createDirectory(
            at: workspace.appendingPathComponent("Gen"), withIntermediateDirectories: true
        )
        try "let g = 1\n".write(to: workspace.appendingPathComponent("Gen/G.swift"), atomically: true, encoding: .utf8)

        let shadow = try SimulationWorkspaceBuilder()
            .makeWorkspace(for: Workspace(path: workspace), baseConfigPath: nil)
        defer { shadow.cleanup() }
        try shadow.applyRule("force_cast", isOptIn: false, isAnalyzer: false, parameterOverrides: nil)

        let config = try YAMLConfigurationEngine.loadConfig(at: shadow.root.appendingPathComponent(".swiftlint.yml"))
        #expect(config.excluded == ["../ws/Gen"])
    }
}
