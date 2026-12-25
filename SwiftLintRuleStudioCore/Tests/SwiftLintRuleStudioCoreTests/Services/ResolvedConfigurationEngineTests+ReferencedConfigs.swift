//
//  ResolvedConfigurationEngineTests+ReferencedConfigs.swift
//  SwiftLintRuleStudioCoreTests
//
//  The configs the root pulls in from outside the workspace's own `.swiftlint.yml` files — a
//  package's `parent_config: ../../.swiftlint.yml`, a remote config — are part of the root
//  configuration in every folder, as those it pulls in from the workspace are.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

extension ResolvedConfigurationEngineTests {
    /// A repository whose config opts in `empty_count` and disables `todo`, with a package
    /// opened on its own at `Packages/Foo` that inherits it.
    private func makePackageWorkspace(inCaches: Bool = false) throws -> (repository: URL, workspace: URL) {
        let repository = try makeWorkspace(inCaches: inCaches)
        try writeConfig("opt_in_rules:\n  - empty_count\ndisabled_rules:\n  - todo\n", at: "", in: repository)
        try writeConfig(
            "parent_config: ../../.swiftlint.yml\ndisabled_rules:\n  - force_cast\n",
            at: "Packages/Foo",
            in: repository
        )
        try writeConfig("disabled_rules:\n  - empty_count\n", at: "Packages/Foo/Sub", in: repository)
        return (repository, repository.appendingPathComponent("Packages/Foo", isDirectory: true))
    }

    @Test("a package's parent_config outside the workspace applies in every folder, attributed to it")
    @MainActor
    func testParentConfigOutsideTheWorkspace() throws {
        let (repository, workspace) = try makePackageWorkspace()
        defer { cleanup(repository) }

        let atSources = resolve(at: "Sources", in: workspace)
        #expect(atSources.layerChain.map(\.displayName) == ["../../.swiftlint.yml", "root"])
        #expect(atSources.optInRules.map(\.identifier) == ["empty_count"])
        #expect(atSources.optInRules.first?.setBy.displayName == "../../.swiftlint.yml")
        #expect(atSources.disabledRules.map(\.identifier) == ["force_cast", "todo"])
        #expect(atSources.disablingLayer(for: "todo")?.relativePath == "../../.swiftlint.yml")
        #expect(atSources.disablingLayer(for: "force_cast")?.isRoot == true)

        // A nested config merges onto the whole root configuration, the repository's part
        // included, and is never passed over for it.
        let atSub = resolve(at: "Sub", in: workspace)
        #expect(atSub.layerChain.map(\.displayName) == ["../../.swiftlint.yml", "root", "Sub"])
        #expect(atSub.skippedLayers.isEmpty)
        #expect(atSub.optInRules.isEmpty)
        #expect(atSub.disabledRules.map(\.identifier) == ["empty_count", "force_cast", "todo"])
    }

    @Test("a remote config applies as SwiftLint last fetched it; one it hasn't fetched contributes nothing")
    @MainActor
    func testRemoteConfigs() throws {
        let workspace = try makeWorkspace()
        defer { cleanup(workspace) }
        try writeConfig(
            "parent_config: https://example.com/base.yml\nchild_config: https://example.com/strict.yml\n",
            at: "",
            in: workspace
        )
        let cached = ConfigTreeDiscovery.remoteConfigCacheURL(for: "https://example.com/base.yml", in: workspace)
        try FileManager.default.createDirectory(
            at: cached.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try "disabled_rules:\n  - todo\n".write(to: cached, atomically: true, encoding: .utf8)

        let resolved = resolve(at: "", in: workspace)
        #expect(resolved.layerChain.map(\.displayName) == [
            "https://example.com/base.yml",
            "root",
            "https://example.com/strict.yml",
        ])
        #expect(resolved.disabledRules.map(\.identifier) == ["todo"])
        #expect(resolved.disablingLayer(for: "todo")?.displayName == "https://example.com/base.yml")
    }

    // MARK: - excluded, included and reporter

    @Test("excluded and included merge across the root configuration, each read from its own config's folder")
    @MainActor
    func testRootConfigurationPathsMerge() throws {
        let repository = try makeWorkspace()
        defer { cleanup(repository) }
        try writeConfig(
            "excluded:\n  - Pods\n  - Packages/Foo/Generated\nincluded:\n  - Packages\n",
            at: "",
            in: repository
        )
        try writeConfig(
            "parent_config: ../../.swiftlint.yml\n"
                + "included:\n  - Generated\n  - Sources\nexcluded:\n  - Sources/Legacy\n",
            at: "Packages/Foo",
            in: repository
        )
        try writeConfig("excluded:\n  - Ignored\n", at: "Packages/Foo/Sub", in: repository)
        let workspace = repository.appendingPathComponent("Packages/Foo", isDirectory: true)

        let resolved = resolve(at: "Sub", in: workspace)
        // The repository's `Packages/Foo/Generated` is the package's `Generated`, which the
        // package's config includes: it drops out. A nested config's `excluded` is ignored.
        #expect(resolved.excluded.map(\.value) == ["../../Pods", "Sources/Legacy"])
        #expect(resolved.excluded.map(\.setBy.displayName) == ["../../.swiftlint.yml", "root"])
        #expect(resolved.included.map(\.value) == ["..", "Generated", "Sources"])
        #expect(resolved.included.map(\.setBy.displayName) == ["../../.swiftlint.yml", "root", "root"])
    }

    @Test("a remote config's excluded is read from the folder of the config that pulled it in")
    @MainActor
    func testRemoteConfigPaths() throws {
        let repository = try makeWorkspace()
        defer { cleanup(repository) }
        try writeConfig("parent_config: https://example.com/base.yml\n", at: "Packages/Foo", in: repository)
        let workspace = repository.appendingPathComponent("Packages/Foo", isDirectory: true)
        let cached = ConfigTreeDiscovery.remoteConfigCacheURL(for: "https://example.com/base.yml", in: workspace)
        try FileManager.default.createDirectory(
            at: cached.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try "excluded:\n  - Generated\n".write(to: cached, atomically: true, encoding: .utf8)

        let resolved = resolve(at: "", in: workspace)
        #expect(resolved.excluded.map(\.value) == ["Generated"])
        #expect(resolved.excluded.first?.setBy.displayName == "https://example.com/base.yml")
    }

    @Test("the reporter is the first config's of the root configuration, not the root config's")
    @MainActor
    func testReporterComesFromTheFurthestParent() throws {
        let (repository, workspace) = try makePackageWorkspace()
        defer { cleanup(repository) }
        try writeConfig(
            "parent_config: ../../.swiftlint.yml\nreporter: json\n",
            at: "Packages/Foo",
            in: repository
        )

        // The repository's config names no reporter: SwiftLint uses its default.
        #expect(resolve(at: "", in: workspace).reporter == nil)

        try writeConfig("reporter: emoji\n", at: "", in: repository)
        let reporter = try #require(resolve(at: "", in: workspace).reporter)
        #expect(reporter.value == "emoji")
        #expect(reporter.setBy.displayName == "../../.swiftlint.yml")
    }

    @Test("${PWD} in excluded and included names the workspace, whichever config writes it")
    @MainActor
    func testWorkingDirectoryInPaths() throws {
        let (repository, workspace) = try makePackageWorkspace()
        defer { cleanup(repository) }
        try writeConfig(
            "excluded:\n  - ${PWD}/Generated\n  - ${PWD}/Sources\n  - ${PWD}Other\nincluded: ${PWD}\n",
            at: "",
            in: repository
        )
        try writeConfig(
            "parent_config: ../../.swiftlint.yml\nincluded:\n  - Sources\nexcluded:\n  - ${PWD}/Vendor\n",
            at: "Packages/Foo",
            in: repository
        )

        let resolved = resolve(at: "", in: workspace)
        // The package's `Sources` is the folder the repository's config excludes, so it drops out.
        #expect(resolved.excluded.map(\.value) == ["Generated", workspace.path + "Other", "Vendor"])
        #expect(resolved.included.map(\.value) == [".", "Sources"])
    }

    @Test("including the config's own folder drops a parent's exclusion of it, as SwiftLint spells it", arguments: [
        ("./", "''", true), (".", "./", true), ("''", ".", true), ("../Foo/", "''", true), ("../Foo", "''", false),
        ("'${PWD}'", "''", false), ("'${PWD}/'", ".", true),
    ])
    @MainActor
    func testOwnFolderCancels(included: String, excluded: String, isDropped: Bool) throws {
        let (repository, workspace) = try makePackageWorkspace()
        defer { cleanup(repository) }
        try writeConfig("excluded: [\(excluded)]\n", at: "Packages/Foo/Base", in: repository)
        let base = workspace.appendingPathComponent("Base/.swiftlint.yml")
        try FileManager.default.moveItem(at: base, to: workspace.appendingPathComponent("base.yml"))
        try writeConfig("parent_config: base.yml\nincluded: [\(included)]\n", at: "Packages/Foo", in: repository)

        #expect(resolve(at: "", in: workspace).excluded.isEmpty == isDropped)
    }

    @Test("a path from ${HOME} or ~/ is in the home folder, whichever config writes it")
    @MainActor
    func testHomeFolderInPaths() throws {
        let (repository, workspace) = try makePackageWorkspace()
        defer { cleanup(repository) }
        let home = try #require(ProcessInfo.processInfo.environment["HOME"])
        try writeConfig("excluded:\n  - ${HOME}/One\n  - ~/Two\n  - ~/Three\n", at: "", in: repository)
        try writeConfig(
            "parent_config: ../../.swiftlint.yml\nincluded:\n  - ${HOME}/Two\n",
            at: "Packages/Foo",
            in: repository
        )

        let resolved = resolve(at: "", in: workspace)
        #expect(resolved.excluded.map(\.value) == [home + "/One", "~/Three"])
        #expect(resolved.included.map(\.value) == [home + "/Two"])
    }

    // MARK: - A file SwiftLint fails on

    @Test("a pulled-in config SwiftLint can't read costs the whole root configuration")
    @MainActor
    func testUnreadableParentConfig() throws {
        let (repository, workspace) = try makePackageWorkspace(inCaches: true)
        defer { cleanup(repository) }
        try writeConfig("disabled_rules: [todo\n", at: "", in: repository)
        try writeConfig(
            "parent_config: ../../.swiftlint.yml\ndisabled_rules: [force_cast]\n"
                + "excluded: [Generated]\nincluded: [Sources]\nreporter: json\n",
            at: "Packages/Foo",
            in: repository
        )

        let atSources = resolve(at: "Sources", in: workspace)
        #expect(atSources.layerChain.isEmpty)
        #expect(atSources.ignoredRootLayers.map(\.displayName) == ["../../.swiftlint.yml", "root"])
        #expect(atSources.skippedLayers.isEmpty)
        #expect(atSources.disabledRules.isEmpty)
        #expect(atSources.excluded.isEmpty)
        #expect(atSources.included.isEmpty)
        #expect(atSources.reporter == nil)

        // Nested configs apply all the same, onto SwiftLint's defaults.
        let atSub = resolve(at: "Sub", in: workspace)
        #expect(atSub.layerChain.map(\.displayName) == ["Sub"])
        #expect(atSub.disabledRules.map(\.identifier) == ["empty_count"])
    }

    @Test("beside a config SwiftLint can't read, a folder's config the root pulls in is a nested one again")
    @MainActor
    func testUnreadableChildConfigBesideANestedOne() throws {
        let workspace = try makeWorkspace(inCaches: true)
        defer { cleanup(workspace) }
        try writeConfig("child_config: Sub/.swiftlint.yml\nopt_in_rules: [empty_count]\n", at: "", in: workspace)
        try writeConfig(
            "child_config: ../strict.yml\ndisabled_rules: [todo]\nexcluded: [Generated]\n",
            at: "Sub",
            in: workspace
        )
        try writeConfig("disabled_rules: [force_try]\n", at: "Sub/Deeper", in: workspace)
        try "disabled_rules: [\n".write(
            to: workspace.appendingPathComponent("strict.yml"),
            atomically: true,
            encoding: .utf8
        )

        #expect(resolve(at: "", in: workspace).layerChain.isEmpty)

        let atSub = resolve(at: "Sub", in: workspace)
        #expect(atSub.layerChain.map(\.displayName) == ["Sub"])
        #expect(atSub.ignoredRootLayers.map(\.displayName) == ["root", "strict.yml"])
        #expect(atSub.disabledRules.map(\.identifier) == ["todo"])
        #expect(atSub.excluded.isEmpty, "a nested config's excluded has no effect")

        let atDeeper = resolve(at: "Sub/Deeper", in: workspace)
        #expect(atDeeper.layerChain.map(\.displayName) == ["Deeper"])
        #expect(atDeeper.disabledRules.map(\.identifier) == ["force_try"])
    }

    @Test("a pulled-in config that is YAML but no mapping is an empty one, as SwiftLint reads it")
    @MainActor
    func testPulledInConfigWithNoMapping() throws {
        let (repository, workspace) = try makePackageWorkspace()
        defer { cleanup(repository) }
        try writeConfig("- todo\n", at: "", in: repository)

        let resolved = resolve(at: "", in: workspace)
        #expect(resolved.layerChain.map(\.displayName) == ["../../.swiftlint.yml", "root"])
        #expect(resolved.ignoredRootLayers.isEmpty)
        #expect(resolved.disabledRules.map(\.identifier) == ["force_cast"])
    }
}
