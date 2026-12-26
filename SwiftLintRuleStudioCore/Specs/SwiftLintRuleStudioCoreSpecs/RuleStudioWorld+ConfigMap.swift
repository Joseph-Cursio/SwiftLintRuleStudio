import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// The Config Map, for the project's files as the scenario has written them.
extension RuleStudioWorld {
    /// The folders the Config Map lists, each with what its row says.
    func configMapRows() throws -> [ConfigTreeRow] {
        let tree = try configTree()
        return ConfigMapPresenter().treeRows(for: tree)
    }

    /// What the Config Map shows for `folder`, a path from the project's folder, or `root` for that folder itself.
    func configMap(for folder: String) throws -> ResolvedConfigDisplay {
        let tree = try configTree()
        // The project's real folder, as the tree has them.
        let directory = folder == "root" ? tree.workspaceRoot : tree.workspaceRoot.appendingPathComponent(folder)
        let resolved = ResolvedConfigurationEngine().resolve(at: directory, in: tree, ruleKinds: RuleKinds(knownRules))
        return ConfigMapPresenter().display(for: resolved, in: tree)
    }

    /// The custom rules the yellow warning names while `folder`, one of those in the list, is selected.
    func customRulesNamedLikeOthers(in folder: String) throws -> [String] {
        let rules = try requireKnownRules()
        let tree = try configTree()
        let names = ConfigMapPresenter().treeRows(for: tree).filter { $0.displayName == folder }.map(\.id)
        guard let config = tree.configs.first(where: { names.contains($0.id) }) else {
            throw StepFailure("The Config Map doesn't list \(folder).")
        }
        return CustomRuleConflictDetector()
            .conflicts(in: config, of: tree, builtInRuleIdentifiers: RuleKinds(rules).identifiers)
            .map(\.ruleIdentifier)
    }

    private func configTree() throws -> ConfigTree {
        try requireNothingRefused()
        let tree = ConfigTreeDiscovery().discover(in: files.project, failedFetch: failedFetch)
        guard !tree.isEmpty else {
            throw StepFailure("The project has no .swiftlint.yml files, so the Config Map is empty.")
        }
        return tree
    }
}
