//
//  ResolveInvariantPropertyLawTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Property laws for `ResolvedConfigurationEngine.resolve(at:in:)` — candidate §5.
//
//  The fold is order-sensitive by design (deeper-wins) and `mergeRootOnlyKeys`
//  treats the root specially, so `(a⊕b)⊕c` vs `a⊕(b⊕c)` is not the right frame
//  and associativity is not chased here. What the fold owes is an *invariant*:
//  `mergeMembership` removes a rule from the opposite set before inserting it,
//  so a rule must never end up both disabled and opted in, by `opt_in_rules` or
//  by `analyzer_rules`, which SwiftLint reads as opt-ins too.
//
//  Generators build a linear three-layer tree (/ws → /ws/a → /ws/a/b) and pick
//  one of its folders to resolve. SwiftLint applies to a folder the root config
//  and the nearest nested config at or above it, and passes over the configs
//  between (`configuration(forDirectory:)`): at /ws/a/b the layers that apply are
//  /ws and /ws/a/b, and /ws/a contributes nothing. So the deeper-wins laws range
//  over the layers that apply, and `skippedLayerContributesNothing` pins the
//  pass-over directly. A rule alphabet of three keeps the layers colliding on
//  most trials — the interesting cases are where a deeper layer contradicts a
//  shallower one, and a wide alphabet would almost never produce that.
//
//  Layers are allowed to contradict *themselves* too — a rule can be generated
//  into `disabled_rules` and the other lists of the same config — so the
//  invariant below is unconditional rather than true only of well-formed input.
//  SwiftLint resolves that contradiction in favour of disabled (verified against
//  0.65.0; see `mergeMembership`), and `sameLayerContradictionResolvesToDisabled`
//  pins that tie-break directly.
//

import Foundation
import PropertyBased
@testable import SwiftLintRuleStudioCore
import Testing

/// One generated layer, kept to primitives so it can cross the generator
/// boundary — `YAMLConfig` is main-actor-isolated and cannot be built inside a
/// `Sendable` closure.
struct LayerSpec: Sendable {
    /// Per rule, the lists that name it, added up: 1 = `disabled_rules`,
    /// 2 = `opt_in_rules`, 4 = `analyzer_rules`. One in `disabled_rules` and another
    /// is the self-contradiction SwiftLint resolves as disabled.
    let membership: [Int]
    /// Per rule: 0 = not configured, 1 = warning, 2 = error.
    let configures: [Int]
    /// Whether this layer sets `excluded` / `included` / `reporter`.
    let setsRootOnlyKeys: Bool
}

@MainActor
@Suite("resolve invariant property laws")
struct ResolveInvariantPropertyLawTests {

    nonisolated private static let ruleNames = ["todo", "force_cast", "line_length"]
    nonisolated static let layerCount = 3
    nonisolated private static let root = URL(fileURLWithPath: "/ws")

    /// `/ws`, `/ws/a`, `/ws/a/b` — a linear chain, so each layer's folder holds
    /// every deeper one's.
    nonisolated static var directories: [URL] {
        [root, root.appendingPathComponent("a"), root.appendingPathComponent("a/b")]
    }

    nonisolated static func layerSpecsGenerator()
    -> Generator<[LayerSpec], some SendableSequenceType> {
        // Membership spans 0...7 so a layer can list a rule in any of the three keys;
        // `configures` only needs 0...2 (unset / warning / error).
        let spec = zip(
            Gen<Int>.int(in: 0...7).array(of: ruleNames.count ... ruleNames.count),
            Gen<Int>.int(in: 0...2).array(of: ruleNames.count ... ruleNames.count),
            Gen<Bool>.bool
        ).map { membership, configures, setsRootOnlyKeys in
            LayerSpec(membership: membership, configures: configures, setsRootOnlyKeys: setsRootOnlyKeys)
        }
        return spec.array(of: layerCount ... layerCount)
    }

    // MARK: - Construction

    private func makeConfig(from spec: LayerSpec) -> YAMLConfigurationEngine.YAMLConfig {
        var config = YAMLConfigurationEngine.YAMLConfig()
        func names(listedIn list: Int) -> [String]? {
            let listed = zip(Self.ruleNames, spec.membership).filter { $0.1 & list != 0 }.map(\.0)
            return listed.isEmpty ? nil : listed
        }

        for (index, name) in Self.ruleNames.enumerated() where spec.configures[index] != 0 {
            config.rules[name] = RuleConfiguration(
                enabled: true,
                severity: spec.configures[index] == 1 ? .warning : .error
            )
        }

        config.disabledRules = names(listedIn: 1)
        config.optInRules = names(listedIn: 2)
        config.analyzerRules = names(listedIn: 4)
        if spec.setsRootOnlyKeys {
            config.excluded = ["Pods"]
            config.included = ["Sources"]
            config.reporter = "json"
        }
        return config
    }

    private func makeDiscovered(
        directory: URL,
        depth: Int,
        config: YAMLConfigurationEngine.YAMLConfig?
    ) -> DiscoveredConfig {
        DiscoveredConfig(
            configPath: directory.appendingPathComponent(".swiftlint.yml"),
            directoryPath: directory,
            relativePath: depth == 0 ? ".swiftlint.yml" : "a/.swiftlint.yml",
            depth: depth,
            isRoot: depth == 0,
            parentID: nil,
            config: config,
            parseError: nil,
            summary: ConfigSummary(
                disabledRuleCount: 0,
                optInRuleCount: 0,
                analyzerRuleCount: 0,
                configuredRuleCount: 0,
                onlyRules: nil,
                setsExcluded: false,
                setsIncluded: false,
                setsReporter: false
            )
        )
    }

    /// One config per spec, at the directory of its depth — leaving out the layer
    /// at `omitted`, as if its folder had no config.
    func makeTree(from specs: [LayerSpec], omitting omitted: Int? = nil) -> ConfigTree {
        let configs = specs.enumerated().filter { $0.offset != omitted }.map { depth, spec in
            makeDiscovered(directory: Self.directories[depth], depth: depth, config: makeConfig(from: spec))
        }
        return ConfigTree(workspaceRoot: Self.root, configs: configs)
    }

    /// The deepest of `layers` whose `selector` is non-zero, or nil.
    nonisolated private static func deepestLayer(
        _ specs: [LayerSpec],
        among layers: [Int],
        where selector: (LayerSpec) -> Int
    ) -> Int? {
        layers.reversed().first { selector(specs[$0]) != 0 }
    }

    // MARK: - The invariant

    @Test("a rule is never both disabled and opted in")
    func mutualExclusionInvariant() async {
        await propertyCheck(input: Self.layerSpecsGenerator(), Self.targetGenerator()) { specs, target in
            let resolved = ResolvedConfigurationEngine()
                .resolve(at: Self.directories[target], in: makeTree(from: specs))

            let disabled = Set(resolved.disabledRules.map(\.identifier))
            let optedIn = Set(resolved.optInRules.map(\.identifier))
            #expect(disabled.isDisjoint(with: optedIn))
            #expect(disabled.isDisjoint(with: resolved.analyzerRules.map(\.identifier)))
        }
    }

    @Test("the deepest applied layer that mentions a rule decides its membership and owns the attribution")
    func deepestMentionWins() async {
        await propertyCheck(input: Self.layerSpecsGenerator(), Self.targetGenerator()) { specs, target in
            let tree = makeTree(from: specs)
            let resolved = ResolvedConfigurationEngine()
                .resolve(at: Self.directories[target], in: tree)

            let disabled = Dictionary(
                uniqueKeysWithValues: resolved.disabledRules.map { ($0.identifier, $0.setBy) }
            )
            let optedIn = Dictionary(
                uniqueKeysWithValues: resolved.optInRules.map { ($0.identifier, $0.setBy) }
            )

            let analyzer = Dictionary(
                uniqueKeysWithValues: resolved.analyzerRules.map { ($0.identifier, $0.setBy) }
            )

            for (index, name) in Self.ruleNames.enumerated() {
                let deepest = Self.deepestLayer(specs, among: Self.appliedLayers(at: target)) {
                    $0.membership[index]
                }
                guard let deepest else {
                    // Unmentioned by every applied layer ⇒ absent from every set.
                    #expect(disabled[name] == nil && optedIn[name] == nil && analyzer[name] == nil)
                    continue
                }
                // Disabled there, whatever else lists it there, or else turned on by
                // each list that names it.
                let lists = specs[deepest].membership[index]
                if lists & 1 != 0 {
                    #expect(disabled[name]?.depth == deepest)
                    #expect(optedIn[name] == nil && analyzer[name] == nil)
                } else {
                    #expect(disabled[name] == nil)
                    #expect(lists & 2 == 0 || optedIn[name]?.depth == deepest)
                    #expect(lists & 4 == 0 || analyzer[name]?.depth == deepest)
                }
            }
        }
    }

    @Test("rule configurations are deeper-wins among applied layers, and keep the next-deepest as history")
    func ruleConfigurationsAreDeeperWins() async {
        await propertyCheck(input: Self.layerSpecsGenerator(), Self.targetGenerator()) { specs, target in
            let resolved = ResolvedConfigurationEngine()
                .resolve(at: Self.directories[target], in: makeTree(from: specs))
            let byIdentifier = Dictionary(
                uniqueKeysWithValues: resolved.ruleConfigurations.map { ($0.identifier, $0) }
            )

            for (index, name) in Self.ruleNames.enumerated() {
                let setters = Self.appliedLayers(at: target).filter { specs[$0].configures[index] != 0 }
                guard let deepest = setters.last else {
                    #expect(byIdentifier[name] == nil)
                    continue
                }
                let entry = byIdentifier[name]
                #expect(entry?.setBy.depth == deepest)

                // The override history is the next-deepest setter, and only that.
                let previous = setters.dropLast().last
                #expect(entry?.previousSetBy?.depth == previous)
                #expect((entry?.previousConfiguration == nil) == (previous == nil))
            }

            // Sorted by identifier, as the accumulator promises.
            #expect(
                resolved.ruleConfigurations.map(\.identifier)
                    == resolved.ruleConfigurations.map(\.identifier).sorted()
            )
        }
    }

    @Test("excluded, included and reporter are honored only from the root layer")
    func rootOnlyKeysIgnoreNestedLayers() async {
        await propertyCheck(input: Self.layerSpecsGenerator(), Self.targetGenerator()) { specs, target in
            let resolved = ResolvedConfigurationEngine()
                .resolve(at: Self.directories[target], in: makeTree(from: specs))

            // Present exactly when the ROOT sets them — a nested layer setting the
            // same keys contributes nothing, however deep it is.
            let rootSets = specs[0].setsRootOnlyKeys
            #expect(resolved.excluded.isEmpty != rootSets)
            #expect(resolved.included.isEmpty != rootSets)
            #expect((resolved.reporter != nil) == rootSets)

            // And when present they are always attributed to the root.
            let excludedByRoot = resolved.excluded.allSatisfy(\.setBy.isRoot)
            let includedByRoot = resolved.included.allSatisfy(\.setBy.isRoot)
            #expect(excludedByRoot && includedByRoot)
            #expect(resolved.reporter.map(\.setBy.isRoot) ?? true)
        }
    }

    @Test("every attribution names a layer that is actually in the chain")
    func attributionsComeFromTheChain() async {
        await propertyCheck(input: Self.layerSpecsGenerator(), Self.targetGenerator()) { specs, target in
            let resolved = ResolvedConfigurationEngine()
                .resolve(at: Self.directories[target], in: makeTree(from: specs))
            let chainIDs = Set(resolved.layerChain.map(\.id))

            for decision in resolved.disabledRules + resolved.optInRules + resolved.analyzerRules {
                #expect(chainIDs.contains(decision.setBy.id))
            }
            for configuration in resolved.ruleConfigurations {
                #expect(chainIDs.contains(configuration.setBy.id))
                if let previous = configuration.previousSetBy {
                    #expect(chainIDs.contains(previous.id))
                }
            }
            let setters = (resolved.excluded + resolved.included).map(\.setBy) + [resolved.reporter?.setBy]
            for setter in setters { #expect(setter.map { chainIDs.contains($0.id) } ?? true) }
        }
    }

    // MARK: - Identity

    @Test("an empty tree resolves to an empty configuration")
    func emptyTreeIsIdentity() {
        let resolved = ResolvedConfigurationEngine()
            .resolve(at: Self.root, in: ConfigTree(workspaceRoot: Self.root, configs: []))

        #expect(resolved.layerChain.isEmpty)
        #expect(resolved.skippedLayers.isEmpty)
        #expect(resolved.disabledRules.isEmpty)
        #expect(resolved.optInRules.isEmpty)
        #expect(resolved.analyzerRules.isEmpty)
        #expect(resolved.ruleConfigurations.isEmpty)
        #expect(resolved.onlyRules == nil)
        #expect(resolved.excluded.isEmpty)
        #expect(resolved.included.isEmpty)
        #expect(resolved.reporter == nil)
    }

    @Test("a chain of configs that set nothing resolves to no decisions")
    func emptyConfigsContributeNothing() {
        let specs = (0 ..< Self.layerCount).map { _ in
            LayerSpec(
                membership: Array(repeating: 0, count: Self.ruleNames.count),
                configures: Array(repeating: 0, count: Self.ruleNames.count),
                setsRootOnlyKeys: false
            )
        }
        let resolved = ResolvedConfigurationEngine()
            .resolve(at: Self.directories[Self.layerCount - 1], in: makeTree(from: specs))

        // The root and the nearest nested config; the one between is passed over.
        #expect(resolved.layerChain.map(\.depth) == [0, Self.layerCount - 1])
        #expect(resolved.skippedLayers.map(\.depth) == Array(1 ..< Self.layerCount - 1))
        #expect(resolved.disabledRules.isEmpty)
        #expect(resolved.optInRules.isEmpty)
        #expect(resolved.ruleConfigurations.isEmpty)
        #expect(resolved.excluded.isEmpty)
    }

    // MARK: - The self-contradiction tie-break

    @Test("one layer listing a rule in both keys resolves to disabled")
    func sameLayerContradictionResolvesToDisabled() {
        // Matches SwiftLint 0.65.0, verified by running it: a config naming
        // `force_unwrapping` in both `disabled_rules` and `opt_in_rules` leaves
        // the rule silent on code that violates it, while `opt_in_rules` alone
        // reports it. A default rule (`todo`) behaves identically, and neither
        // case emits a warning — the contradiction is resolved, not rejected.
        var config = YAMLConfigurationEngine.YAMLConfig()
        config.disabledRules = ["todo"]
        config.optInRules = ["todo"]

        let tree = ConfigTree(
            workspaceRoot: Self.root,
            configs: [makeDiscovered(directory: Self.root, depth: 0, config: config)]
        )
        let resolved = ResolvedConfigurationEngine().resolve(at: Self.root, in: tree)

        #expect(resolved.disabledRules.map(\.identifier) == ["todo"])
        #expect(resolved.optInRules.isEmpty)
    }

    @Test("a self-contradicting layer still loses to a deeper layer that opts in")
    func deeperOptInBeatsAShallowerContradiction() {
        // The tie-break is *within* a layer only — it must not make the disabled
        // side sticky across layers.
        var rootConfig = YAMLConfigurationEngine.YAMLConfig()
        rootConfig.disabledRules = ["todo"]
        rootConfig.optInRules = ["todo"]
        var childConfig = YAMLConfigurationEngine.YAMLConfig()
        childConfig.optInRules = ["todo"]

        let child = Self.directories[1]
        let tree = ConfigTree(
            workspaceRoot: Self.root,
            configs: [
                makeDiscovered(directory: Self.root, depth: 0, config: rootConfig),
                makeDiscovered(directory: child, depth: 1, config: childConfig),
            ]
        )
        let resolved = ResolvedConfigurationEngine().resolve(at: child, in: tree)

        #expect(resolved.disabledRules.isEmpty)
        #expect(resolved.optInRules.map(\.identifier) == ["todo"])
    }
}
