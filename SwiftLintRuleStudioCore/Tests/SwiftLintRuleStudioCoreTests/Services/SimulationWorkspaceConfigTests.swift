//
//  SimulationWorkspaceConfigTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The mirror reproduces which configuration SwiftLint gives each file — including the ones it
//  finds beside and above the workspace — or refuses a setup it can't.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct SimulationWorkspaceConfigTests {

    // MARK: - Helpers

    /// Puts the mirrors a test makes in its own temp folder, so it can look around them.
    nonisolated private final class IsolatedFileManager: FileManager, @unchecked Sendable {
        let folder: URL

        init(folder: URL) {
            self.folder = folder
            super.init()
        }

        override var temporaryDirectory: URL { folder }
    }

    /// `<base>/ws` holding `.swiftlint.yml` and `Sources/A.swift`, mirrored into a temp folder
    /// of its own — not in `<base>`, whose configs would be above every mirror.
    private struct Layout {
        let base: URL
        let workspace: URL
        let fileManager: IsolatedFileManager

        func remove() {
            try? FileManager.default.removeItem(at: base)
            try? FileManager.default.removeItem(at: fileManager.folder)
        }

        var containers: [URL] {
            let parent = fileManager.folder.appendingPathComponent("SwiftLintRuleStudio")
            return (try? FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? []
        }
    }

    private func makeLayout(config: String) throws -> Layout {
        let id = UUID().uuidString
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShadowConfigTests-\(id)", isDirectory: true)
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShadowConfigTests-mirrors-\(id)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let layout = Layout(
            base: base,
            workspace: base.appendingPathComponent("ws", isDirectory: true),
            fileManager: IsolatedFileManager(folder: temp)
        )
        try write(config, to: layout.workspace.appendingPathComponent(".swiftlint.yml"))
        try write("let a = 1\n", to: layout.workspace.appendingPathComponent("Sources/A.swift"))
        return layout
    }

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    private func makeShadow(_ layout: Layout) throws -> SimulationWorkspace {
        let shadow = try SimulationWorkspaceBuilder(fileManager: layout.fileManager)
            .makeWorkspace(for: Workspace(path: layout.workspace), baseConfigPath: nil)
        try shadow.applyRule("force_cast", isOptIn: false, isAnalyzer: false, parameterOverrides: nil)
        return shadow
    }

    private func loadConfig(at url: URL) throws -> YAMLConfigurationEngine.YAMLConfig {
        try YAMLConfigurationEngine.loadConfig(at: url)
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    // MARK: - Configs SwiftLint can't read, or reads as empty

    @Test("a nested config SwiftLint can't read is mirrored as it is, and one that is a list as empty")
    func unreadableNestedConfigIsKept() throws {
        let layout = try makeLayout(config: "disabled_rules:\n  - todo\n")
        defer { layout.remove() }
        try write("line_length: [\n", to: layout.workspace.appendingPathComponent("Sources/.swiftlint.yml"))
        try write("- todo\n", to: layout.workspace.appendingPathComponent("Sources/Sub/.swiftlint.yml"))

        let shadow = try makeShadow(layout)
        defer { shadow.cleanup() }
        try shadow.applyRule("force_cast", isOptIn: false, isAnalyzer: false, parameterOverrides: nil)

        // SwiftLint stops on the first where it needs it; skipping either would hand the folder the root config.
        let kept = try String(contentsOfFile: shadow.root.path + "/Sources/.swiftlint.yml", encoding: .utf8)
        let list = try loadConfig(at: shadow.root.appendingPathComponent("Sources/Sub/.swiftlint.yml"))
        #expect(kept == "line_length: [\n" && list.disabledRules == nil)
    }

    @Test("a config the root config pulls in that SwiftLint can't read fails the simulation, saying what follows")
    func unreadableParentConfigFails() throws {
        let layout = try makeLayout(config: "parent_config: base.yml\n")
        defer { layout.remove() }
        try write("line_length: [\n", to: layout.workspace.appendingPathComponent("base.yml"))

        let error = #expect(throws: MirrorUnsupportedSetupError.self) {
            _ = try makeShadow(layout)
        }
        #expect(error?.reason.contains("falls back to its default configuration") == true)
    }

    @Test("a root config that is a list is read as empty, as SwiftLint reads it")
    func rootConfigWithoutMappingIsEmpty() throws {
        let layout = try makeLayout(config: "- todo\n")
        defer { layout.remove() }

        let shadow = try makeShadow(layout)
        defer { shadow.cleanup() }

        #expect(try loadConfig(at: shadow.root.appendingPathComponent(".swiftlint.yml")).disabledRules == nil)
    }

    @Test("a root config SwiftLint can't read fails the simulation and leaves no container")
    func unreadableRootConfigFails() throws {
        let layout = try makeLayout(config: "line_length: [\n")
        defer { layout.remove() }

        // SwiftLint lints with its defaults, whatever is turned on here.
        #expect(throws: RejectedConfigurationError.self) {
            _ = try makeShadow(layout)
        }
        #expect(layout.containers.isEmpty)
    }

    @Test(
        "a nested config with nothing in it is mirrored, so lookups stop there as in SwiftLint",
        arguments: ["# nothing yet\n", "---\n"]
    )
    func emptyNestedConfigIsMirrored(content: String) throws {
        let layout = try makeLayout(config: "disabled_rules:\n  - todo\n")
        defer { layout.remove() }
        try write("line_length: 60\n", to: layout.workspace.appendingPathComponent("Sources/.swiftlint.yml"))
        try write(content, to: layout.workspace.appendingPathComponent("Sources/Sub/.swiftlint.yml"))
        try write("let b = 1\n", to: layout.workspace.appendingPathComponent("Sources/Sub/B.swift"))

        let shadow = try makeShadow(layout)
        defer { shadow.cleanup() }

        // Left out, `Sub` would get `Sources`' line length; SwiftLint gives it the root's.
        #expect(exists(shadow.root.appendingPathComponent("Sources/Sub/.swiftlint.yml")))
    }

    // MARK: - Configs beside and above the workspace

    @Test("a parent config beside the workspace is mirrored beside the lint root, and the rule enabled in it")
    func parentConfigBesideIsMirrored() throws {
        let layout = try makeLayout(config: "parent_config: ../base.yml\n")
        defer { layout.remove() }
        try write("disabled_rules:\n  - force_cast\n", to: layout.base.appendingPathComponent("base.yml"))

        let shadow = try makeShadow(layout)
        defer { shadow.cleanup() }

        let parent = shadow.root.deletingLastPathComponent().appendingPathComponent("base.yml")
        #expect(try loadConfig(at: parent).disabledRules?.contains("force_cast") != true)
        let root = try String(contentsOf: shadow.root.appendingPathComponent(".swiftlint.yml"), encoding: .utf8)
        #expect(root.contains("parent_config: ../base.yml"))
    }

    @Test("a parent config in the folder holding the workspace isn't mistaken for a config above it")
    func parentConfigAtTheContainerIsPassedOver() throws {
        // SwiftLint passes over the configs that make up the configuration when it looks for a
        // file's nested config; so the hosted folder below finds nothing above it.
        let layout = try makeLayout(config: "parent_config: ../.swiftlint.yml\nincluded:\n  - Sources\n  - ../Shared\n")
        defer { layout.remove() }
        try write("line_length: 100\n", to: layout.base.appendingPathComponent(".swiftlint.yml"))
        try write("let s = 1\n", to: layout.base.appendingPathComponent("Shared/S.swift"))

        let shadow = try makeShadow(layout)
        defer { shadow.cleanup() }

        let container = shadow.root.deletingLastPathComponent()
        #expect(exists(container.appendingPathComponent("Shared/S.swift")))
        let parent = try String(contentsOf: container.appendingPathComponent(".swiftlint.yml"), encoding: .utf8)
        #expect(parent.contains("line_length: 100"))
    }

    @Test("an outside file a link points at, beside the workspace, is copied to its own place there")
    func fileBesideTheWorkspaceKeepsItsPlace() throws {
        // So `excluded: [../Shared/Sources]` excludes the copy, as it excludes the real file.
        let layout = try makeLayout(config: "excluded:\n  - ../Shared/Sources\n")
        defer { layout.remove() }
        try write("let s = 1\n", to: layout.base.appendingPathComponent("Shared/Sources/S.swift"))
        try FileManager.default.createSymbolicLink(
            atPath: layout.workspace.appendingPathComponent("Sources/S.swift").path,
            withDestinationPath: "../../Shared/Sources/S.swift"
        )

        let shadow = try makeShadow(layout)
        defer { shadow.cleanup() }

        let copy = shadow.root.deletingLastPathComponent().appendingPathComponent("Shared/Sources/S.swift")
        #expect(exists(copy))
        #expect(
            shadow.root.appendingPathComponent("Sources/S.swift").resolvingSymlinksInPath().path
                == copy.resolvingSymlinksInPath().path
        )
    }

    @Test("under /private the nearest config above the workspace is mirrored at the container")
    func configAboveIsMirroredUnderPrivate() throws {
        // There SwiftLint climbs out of the workspace for the files in it, as it climbs out of a
        // mirror's lint root under /private with it.
        let layout = try makeLayout(config: "disabled_rules:\n  - todo\n")
        defer { layout.remove() }
        try write("line_length: 70\n", to: layout.base.appendingPathComponent(".swiftlint.yml"))

        let shadow = try makeShadow(layout)
        defer { shadow.cleanup() }

        let above = shadow.root.deletingLastPathComponent().appendingPathComponent(".swiftlint.yml")
        #expect(try String(contentsOf: above, encoding: .utf8).contains("line_length: 70"))
    }

    @Test("a config above the folder mirrors are made in fails a simulation that would climb to it")
    func strayConfigAboveTheMirrorsFails() throws {
        let layout = try makeLayout(config: "disabled_rules:\n  - todo\n")
        defer { layout.remove() }
        try write("line_length: 10\n", to: layout.fileManager.folder.appendingPathComponent(".swiftlint.yml"))

        #expect(throws: MirrorUnsupportedSetupError.self) {
            _ = try makeShadow(layout)
        }
        #expect(layout.containers.isEmpty)
    }

    // MARK: - Where mirrors go

    @Test("a workspace under /private is mirrored in the temp folder, any other in the caches folder")
    func mirrorsFolder() throws {
        let layout = try makeLayout(config: "disabled_rules:\n  - todo\n")
        defer { layout.remove() }
        let scope = try MirrorScope.make(workspaceRoot: layout.workspace, rootConfig: nil)

        let temp = try SimulationWorkspaceBuilder.mirrorsFolder(for: scope, fileManager: layout.fileManager)
        #expect(temp == layout.fileManager.folder.appendingPathComponent("SwiftLintRuleStudio", isDirectory: true))

        let caches = try #require(FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first)
        let home = try SimulationWorkspaceBuilder.mirrorsFolder(for: scope.underPrivate(false), fileManager: .default)
        #expect(home.path.hasPrefix(caches.path + "/"))
        #expect(!MirrorScope.isUnderPrivate(caches))
    }

    @Test("a workspace on a volume that tells names apart by case is mirrored on one that does too, or refused")
    func caseSensitiveVolume() throws {
        let layout = try makeLayout(config: "disabled_rules:\n  - todo\n")
        defer { layout.remove() }
        let scope = try MirrorScope.make(workspaceRoot: layout.workspace, rootConfig: nil)
        let workspace = scope.workspaceRoot

        // The usual folder matches: it is used.
        let same = try SimulationWorkspaceBuilder.mirrorsFolder(for: scope, fileManager: layout.fileManager) { _ in
            false
        }
        #expect(same == layout.fileManager.folder.appendingPathComponent("SwiftLintRuleStudio", isDirectory: true))

        // It doesn't, but the workspace's volume has a temporary folder that does: that is used.
        let onVolume = try SimulationWorkspaceBuilder.mirrorsFolder(for: scope, fileManager: .default) { url in
            url.path.hasPrefix(workspace) || url.path.contains("TemporaryItems")
        }
        #expect(onVolume.path.contains("TemporaryItems"))

        // Nowhere matches: refused.
        #expect(throws: MirrorUnsupportedSetupError.self) {
            try SimulationWorkspaceBuilder.mirrorsFolder(for: scope, fileManager: .default) { url in
                url.path.hasPrefix(workspace)
            }
        }
    }

    @Test("a refusal over case says which way the workspace's volume goes, and what a copy would get wrong")
    func caseMismatchReason() throws {
        let layout = try makeLayout(config: "disabled_rules:\n  - todo\n")
        defer { layout.remove() }
        let scope = try MirrorScope.make(workspaceRoot: layout.workspace, rootConfig: nil)
        let workspace = scope.workspaceRoot

        // Only the workspace's volume goes that way, so nowhere to mirror it matches.
        func reason(workspaceIsCaseSensitive: Bool) -> String? {
            do {
                _ = try SimulationWorkspaceBuilder.mirrorsFolder(for: scope, fileManager: .default) { url in
                    url.path.hasPrefix(workspace) == workspaceIsCaseSensitive
                }
                return nil
            } catch {
                return (error as? MirrorUnsupportedSetupError)?.reason
            }
        }
        let sensitive = "\(workspace) is on a volume that tells file names apart by case, and the simulation has "
            + "nowhere to copy it that does too; in a copy, names that differ only in case would collide."
        let insensitive = "\(workspace) is on a volume that doesn't tell file names apart by case, and the "
            + "simulation has nowhere to copy it that doesn't too; in a copy, names that differ only in case would "
            + "come apart."

        #expect(reason(workspaceIsCaseSensitive: true) == sensitive)
        #expect(reason(workspaceIsCaseSensitive: false) == insensitive)
    }

    @Test("a mirrors folder not made yet is judged by the nearest folder above it that is")
    func mirrorsFolderNotMadeYet() throws {
        let layout = try makeLayout(config: "disabled_rules:\n  - todo\n")
        defer { layout.remove() }
        let scope = try MirrorScope.make(workspaceRoot: layout.workspace, rootConfig: nil)
        try #require(layout.fileManager.folder.path.hasPrefix("/var/"), "the temporary directory isn't under /var")
        // Spelled under /private, so it counts as there before it exists, as the temp folder does.
        let missing = URL(fileURLWithPath: "/private" + layout.fileManager.folder.path, isDirectory: true)
            .appendingPathComponent("Not/Made", isDirectory: true)
        let unmade = IsolatedFileManager(folder: missing)

        // As on a real volume, only a folder that exists can say it tells names apart by case.
        let folder = try SimulationWorkspaceBuilder.mirrorsFolder(for: scope, fileManager: unmade) { url in
            FileManager.default.fileExists(atPath: url.path)
        }

        #expect(folder == missing.appendingPathComponent("SwiftLintRuleStudio", isDirectory: true))
    }

    @Test("a workspace under /private, with nowhere under /private to mirror it, is refused")
    func noPrivateFolderToMirrorIn() throws {
        let layout = try makeLayout(config: "disabled_rules:\n  - todo\n")
        defer { layout.remove() }
        let scope = try MirrorScope.make(workspaceRoot: layout.workspace, rootConfig: nil)
        // As in the sandboxed edition, whose temp folder is in its container.
        let sandboxed = IsolatedFileManager(folder: FileManager.default.homeDirectoryForCurrentUser)

        #expect(throws: MirrorUnsupportedSetupError.self) {
            try SimulationWorkspaceBuilder.mirrorsFolder(for: scope, fileManager: sandboxed)
        }
    }
}
