//
//  ResolvedConfigurationEngineTests.swift
//  SwiftLintRuleStudioTests
//
//  Tests for ResolvedConfigurationEngine — merging a workspace's nested
//  `.swiftlint.yml` layers into the effective config for a folder, with
//  per-decision attribution. Each test encodes a row of the merge-semantics
//  table in docs/nested-config-visibility.md.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct ResolvedConfigurationEngineTests {

    // MARK: - Helpers

    /// In the temporary folder, which is under `/private`, unless it is to be in the user's caches. SwiftLint applies a
    /// root config whose configuration it drops only in the first (``ConfigTree/appliesRootConfigAlone``).
    func makeWorkspace(inCaches: Bool = false) throws -> URL {
        let root = (inCaches ? URL.cachesDirectory : FileManager.default.temporaryDirectory)
            .appendingPathComponent("ResolvedConfigTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    @discardableResult
    func writeConfig(_ content: String, at relativeDirectory: String, in root: URL) throws -> URL {
        let directory = relativeDirectory.isEmpty
            ? root
            : root.appendingPathComponent(relativeDirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let configPath = directory.appendingPathComponent(".swiftlint.yml")
        try content.write(to: configPath, atomically: true, encoding: .utf8)
        return configPath
    }

    func cleanup(_ root: URL) {
        try? FileManager.default.removeItem(at: root)
    }

    /// Workspace mirroring the doc's running example:
    /// - root: opts in force_unwrapping, configures line_length, sets excluded /
    ///   reporter / analyzer_rules
    /// - Tests: disables force_try + force_unwrapping, sets a (nested, ignored)
    ///   excluded
    /// - Sources/Legacy: overrides line_length
    private func makeLayeredWorkspace() throws -> URL {
        let root = try makeWorkspace()
        try writeConfig(
            """
            opt_in_rules:
              - force_unwrapping
            analyzer_rules:
              - unused_declaration
            excluded:
              - Generated
            reporter: "xcode"
            line_length:
              warning: 120
            """,
            at: "",
            in: root
        )
        try writeConfig(
            """
            disabled_rules:
              - force_try
              - force_unwrapping
            excluded:
              - IgnoredInTests.swift
            """,
            at: "Tests",
            in: root
        )
        try writeConfig("line_length:\n  warning: 200\n", at: "Sources/Legacy", in: root)
        return root
    }

    func resolve(at relativeDirectory: String, in root: URL) -> ResolvedConfiguration {
        let directory = relativeDirectory.isEmpty
            ? root
            : root.appendingPathComponent(relativeDirectory, isDirectory: true)
        let tree = ConfigTreeDiscovery().discover(in: root)
        return ResolvedConfigurationEngine().resolve(at: directory, in: tree)
    }

    // MARK: - Inheritance into a config-less folder

    @Test("a folder with no config inherits the root layer")
    @MainActor
    func testInheritsRootForConfiglessFolder() throws {
        let root = try makeLayeredWorkspace()
        defer { cleanup(root) }

        let resolved = resolve(at: "Sources/Feature", in: root)

        #expect(resolved.layerChain.map(\.displayName) == ["root"])
        #expect(resolved.disabledRules.isEmpty)
        #expect(resolved.optInRules.map(\.identifier) == ["force_unwrapping"])
        #expect(resolved.optInRules.first?.setBy.isRoot == true)
        #expect(resolved.reporter?.value == "xcode")
        #expect(resolved.analyzerRules.map(\.identifier) == ["unused_declaration"])
    }

    // MARK: - disabled / opt-in accumulation + attribution

    @Test("nested disabled_rules accumulate and attribute to the disabling layer")
    @MainActor
    func testDisabledAccumulationAndAttribution() throws {
        let root = try makeLayeredWorkspace()
        defer { cleanup(root) }

        let resolved = resolve(at: "Tests", in: root)

        #expect(resolved.layerChain.map(\.displayName) == ["root", "Tests"])

        let disabledIdentifiers = Set(resolved.disabledRules.map(\.identifier))
        #expect(disabledIdentifiers == ["force_try", "force_unwrapping"])

        // force_unwrapping was opted-in at root, then disabled by Tests → its
        // final state is "disabled, set by Tests", and it is no longer opted-in.
        #expect(resolved.disablingLayer(for: "force_unwrapping")?.displayName == "Tests")
        #expect(resolved.optInRules.contains { $0.identifier == "force_unwrapping" } == false)
    }

    // MARK: - rule configuration override + previous value

    @Test("a deeper layer overrides a rule config and records the prior value")
    @MainActor
    func testRuleConfigurationOverride() throws {
        let root = try makeLayeredWorkspace()
        defer { cleanup(root) }

        let atLegacy = resolve(at: "Sources/Legacy", in: root)
        let legacyLineLength = try #require(atLegacy.configuration(for: "line_length"))
        #expect(legacyLineLength.setBy.displayName == "Legacy")
        #expect(legacyLineLength.overridesAncestor)
        #expect(legacyLineLength.previousSetBy?.isRoot == true)
        #expect(legacyLineLength.configuration != legacyLineLength.previousConfiguration)

        let atRoot = resolve(at: "", in: root)
        let rootLineLength = try #require(atRoot.configuration(for: "line_length"))
        #expect(rootLineLength.setBy.isRoot == true)
        #expect(rootLineLength.overridesAncestor == false)
    }

    // MARK: - excluded is root-only (the trap)

    @Test("excluded is honored only from the root; nested excluded is ignored")
    @MainActor
    func testExcludedIsRootOnly() throws {
        let root = try makeLayeredWorkspace()
        defer { cleanup(root) }

        let resolved = resolve(at: "Tests", in: root)

        #expect(resolved.excluded.map(\.value) == ["Generated"])
        let excludedByRoot = resolved.excluded.allSatisfy(\.setBy.isRoot)
        #expect(excludedByRoot)
        // The Tests-layer `excluded: [IgnoredInTests.swift]` must NOT appear.
    }

    // MARK: - only_rules hard reset

    @Test("only_rules in a nested layer hard-resets the subtree")
    @MainActor
    func testOnlyRulesHardReset() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("opt_in_rules:\n  - empty_count\ndisabled_rules:\n  - todo\n", at: "", in: root)
        try writeConfig("only_rules:\n  - todo\n  - line_length\n", at: "Sub", in: root)

        let atSub = resolve(at: "Sub", in: root)
        #expect(atSub.isOnlyRulesMode)
        #expect(atSub.onlyRules?.identifiers == ["line_length", "todo"])
        #expect(atSub.onlyRules?.declaredBy.displayName == "Sub")
        // The root's decisions no longer decide anything beneath the whitelist.
        #expect(atSub.optInRules.isEmpty)
        #expect(atSub.disabledRules.isEmpty)

        let atRoot = resolve(at: "", in: root)
        #expect(atRoot.isOnlyRulesMode == false)
    }

    @Test("an empty only_rules is no list: the layer stays in default mode")
    @MainActor
    func testEmptyOnlyRulesIsNoList() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("only_rules: []\ndisabled_rules:\n  - todo\n", at: "", in: root)

        let resolved = resolve(at: "", in: root)
        #expect(resolved.isOnlyRulesMode == false)
        #expect(resolved.disabledRules.map(\.identifier) == ["todo"])
    }

    @Test("an empty only_rules beneath a parent's keeps the parent's list")
    @MainActor
    func testEmptyOnlyRulesKeepsParentList() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("only_rules:\n  - force_cast\n  - todo\n", at: "", in: root)
        try writeConfig("only_rules: []\n", at: "Sub", in: root)

        let atSub = resolve(at: "Sub", in: root)
        #expect(atSub.onlyRules?.identifiers == ["force_cast", "todo"])
        #expect(atSub.onlyRules?.declaredBy.isRoot == true)
    }

    // MARK: - Deprecated aliases (#101)

    @Test("a child disabling a rule under its alias turns off the rule its parent opted in, in one row")
    @MainActor
    func testAliasInChildDisabledRulesOverridesParent() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("opt_in_rules:\n  - shorthand_optional_binding\n", at: "", in: root)
        try writeConfig("disabled_rules:\n  - if_let_shadowing\n", at: "Sub", in: root)

        let tree = ConfigTreeDiscovery().discover(in: root)
        let atSub = ResolvedConfigurationEngine().resolve(at: root.appendingPathComponent("Sub"), in: tree)

        #expect(atSub.disabledRules.map(\.identifier) == ["shorthand_optional_binding"])
        #expect(atSub.disablingLayer(for: "shorthand_optional_binding")?.displayName == "Sub")
        #expect(atSub.optInRules.isEmpty)

        let rows = ConfigMapPresenter().display(for: atSub, in: tree).ruleRows
        #expect(rows.map(\.id) == ["shorthand_optional_binding"])
        #expect(rows.first?.state == "off (disabled)")
    }

    @Test("a child opting in a rule its parent disabled under an alias turns it back on")
    @MainActor
    func testChildOptInOverridesAliasInParentDisabledRules() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("disabled_rules:\n  - variable_name\n", at: "", in: root)
        try writeConfig("opt_in_rules:\n  - identifier_name\n", at: "Sub", in: root)

        let atRoot = resolve(at: "", in: root)
        #expect(atRoot.disabledRules.map(\.identifier) == ["identifier_name"])

        let atSub = resolve(at: "Sub", in: root)
        #expect(atSub.disabledRules.isEmpty)
        #expect(atSub.optInRules.map(\.identifier) == ["identifier_name"])
        #expect(atSub.optInRules.first?.setBy.displayName == "Sub")
    }

    @Test("a layer naming one rule in both lists, once by its alias, leaves it disabled")
    @MainActor
    func testAliasAndCurrentNameInOneLayerResolveToDisabled() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig(
            "disabled_rules:\n  - redundant_self_in_closure\nopt_in_rules:\n  - redundant_self\n",
            at: "",
            in: root
        )

        let resolved = resolve(at: "", in: root)
        #expect(resolved.disabledRules.map(\.identifier) == ["redundant_self"])
        #expect(resolved.optInRules.isEmpty)
    }

    @Test("only_rules names each rule once, under its current name")
    @MainActor
    func testOnlyRulesReadsAliases() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig(
            "only_rules:\n  - variable_name\n  - identifier_name\n  - force_cast\n",
            at: "",
            in: root
        )

        let resolved = resolve(at: "", in: root)
        #expect(resolved.onlyRules?.identifiers == ["force_cast", "identifier_name"])
    }

    @Test("a child configuring a rule under its current name overrides its parent's alias, in one row")
    @MainActor
    func testRuleConfigurationUnderAliasIsOverridden() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("variable_name:\n  min_length: 2\n", at: "", in: root)
        try writeConfig("identifier_name:\n  min_length: 3\n", at: "Sub", in: root)

        let tree = ConfigTreeDiscovery().discover(in: root)
        let atSub = ResolvedConfigurationEngine().resolve(at: root.appendingPathComponent("Sub"), in: tree)

        #expect(atSub.ruleConfigurations.map(\.identifier) == ["identifier_name"])
        let identifierName = try #require(atSub.configuration(for: "identifier_name"))
        #expect(identifierName.setBy.displayName == "Sub")
        #expect(identifierName.overridesAncestor)
        #expect(identifierName.previousSetBy?.isRoot == true)

        let rows = ConfigMapPresenter().display(for: atSub, in: tree).ruleRows
        #expect(rows.map(\.id) == ["identifier_name"])
    }

    @Test("a rule configured only under its alias resolves under its current name")
    @MainActor
    func testRuleConfiguredOnlyUnderAlias() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("variable_name:\n  min_length: 2\n", at: "", in: root)

        let tree = ConfigTreeDiscovery().discover(in: root)
        let resolved = ResolvedConfigurationEngine().resolve(at: root, in: tree)

        let identifierName = try #require(resolved.configuration(for: "identifier_name"))
        #expect(identifierName.identifier == "identifier_name")
        #expect(ConfigMapPresenter().display(for: resolved, in: tree).ruleRows.map(\.id) == ["identifier_name"])
    }

    @Test("a layer configuring a rule under both names keeps the current name's entry")
    @MainActor
    func testRuleConfiguredUnderBothNamesInOneLayer() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig(
            "variable_name:\n  min_length: 2\nidentifier_name:\n  min_length: 3\n",
            at: "Sub",
            in: root
        )

        let resolved = resolve(at: "Sub", in: root)
        #expect(resolved.ruleConfigurations.map(\.identifier) == ["identifier_name"])
        let identifierName = try #require(resolved.configuration(for: "identifier_name"))
        #expect(identifierName.overridesAncestor == false)
        #expect(identifierName.configuration.parameters?["min_length"]?.value as? Int == 3)
    }
}
