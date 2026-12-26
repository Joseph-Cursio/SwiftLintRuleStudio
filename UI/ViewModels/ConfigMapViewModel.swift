//
//  ConfigMapViewModel.swift
//  SwiftLintRuleStudio
//
//  ViewModel for the Config Map: discovers the workspace's nested .swiftlint.yml
//  tree and resolves the effective config for a selected folder. The heavy
//  lifting lives in Core (ConfigTreeDiscovery / ResolvedConfigurationEngine /
//  ConfigMapPresenter); this is a thin orchestration layer.
//

import Foundation
import Observation
import SwiftLintCLISeam
import SwiftLintRuleStudioCore

@MainActor
@Observable
class ConfigMapViewModel {
    /// Sparse config-tree rows for the sidebar list.
    var treeRows: [ConfigTreeRow] = []
    /// The selected config row (drives the inspector).
    var selectedRowID: URL?
    /// The resolved-config inspector content for the selected folder.
    var resolvedDisplay: ResolvedConfigDisplay?
    /// Advisories for the selected config (e.g. a custom rule shadowing a built-in).
    var conflicts: [CustomRuleConflict] = []
    var isLoading: Bool = false

    /// Whether a workspace is open to map.
    var hasWorkspace: Bool { workspacePath != nil }

    private let workspacePath: URL?
    /// SwiftLint's rules, which are still loading when the map opens early.
    private(set) var ruleKinds: RuleKinds
    private let remoteConfigFetches: RemoteConfigFetches
    private let mutualReferences: MutualReferences
    private let discovery = ConfigTreeDiscovery()
    // No stored properties at all — `nonisolated public init() {}` and a `resolve` that is a
    // function of its arguments. There is nothing to inject and nothing a test could
    // substitute; the three siblings on either side of this line are the same shape and go
    // unreported only because "Discovery", "Presenter" and "Detector" are not service suffixes.
    // swiftprojectlint:disable:next direct-instantiation
    private let engine = ResolvedConfigurationEngine()
    private let presenter = ConfigMapPresenter()
    private let conflictDetector = CustomRuleConflictDetector()
    private var tree: ConfigTree?
    /// The row the inspector shows. It stays on show when the list's selection is cleared.
    private var shownRowID: URL?

    init(
        workspacePath: URL?,
        ruleKinds: RuleKinds = .unknown,
        remoteConfigFetches: RemoteConfigFetches = RemoteConfigFetches(),
        mutualReferences: MutualReferences = .usedOnSomeRuns
    ) {
        self.workspacePath = workspacePath
        self.remoteConfigFetches = remoteConfigFetches
        self.mutualReferences = mutualReferences
        self.ruleKinds = ruleKinds
    }

    /// Works out the folder on show again for the rules SwiftLint turns out to have.
    func update(ruleKinds: RuleKinds) {
        self.ruleKinds = ruleKinds
        if let shownRowID {
            show(rowID: shownRowID)
        }
    }

    /// Discovers the config tree and selects the root config (if any).
    func load() {
        guard let workspacePath else {
            tree = nil
            treeRows = []
            resolvedDisplay = nil
            conflicts = []
            selectedRowID = nil
            shownRowID = nil
            return
        }
        discoverTree(in: workspacePath)

        if let initialRow = treeRows.first(where: \.isRoot) ?? treeRows.first {
            select(rowID: initialRow.id)
        } else {
            selectedRowID = nil
            shownRowID = nil
            resolvedDisplay = nil
        }
    }

    /// Discovers the config tree again, and goes on showing the same folder while it has a config.
    func refresh() {
        guard let workspacePath, let shownRowID else {
            load()
            return
        }
        discoverTree(in: workspacePath)
        if treeRows.contains(where: { $0.id == shownRowID }) {
            show(rowID: shownRowID)
        } else {
            load()
        }
    }

    private func discoverTree(in workspacePath: URL) {
        isLoading = true
        let discovered = discovery.discover(
            in: workspacePath,
            failedFetch: remoteConfigFetches.failure(in: workspacePath),
            mutualReferences: mutualReferences
        )
        tree = discovered
        treeRows = presenter.treeRows(for: discovered)
        isLoading = false
    }

    /// Resolves and presents the effective config for the selected config's folder,
    /// and computes any advisories for that config.
    func select(rowID: URL) {
        selectedRowID = rowID
        show(rowID: rowID)
    }

    private func show(rowID: URL) {
        shownRowID = rowID
        guard let tree,
              let config = tree.configs.first(where: { $0.id == rowID }) else {
            resolvedDisplay = nil
            conflicts = []
            return
        }
        let resolved = engine.resolve(at: config.directoryPath, in: tree, ruleKinds: ruleKinds)
        resolvedDisplay = presenter.display(for: resolved, in: tree)

        conflicts = conflictDetector.conflicts(
            in: config,
            of: tree,
            builtInRuleIdentifiers: ruleKinds.identifiers
        )
    }
}
