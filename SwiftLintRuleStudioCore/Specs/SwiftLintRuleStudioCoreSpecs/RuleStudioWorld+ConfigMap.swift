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
        let directory = folder == "root" ? files.project : files.project.appendingPathComponent(folder)
        let resolved = ResolvedConfigurationEngine().resolve(at: directory, in: tree, ruleKinds: RuleKinds(knownRules))
        return ConfigMapPresenter().display(for: resolved, in: tree)
    }

    private func configTree() throws -> ConfigTree {
        try requireNothingRefused()
        let tree = ConfigTreeDiscovery().discover(in: files.project)
        guard !tree.isEmpty else {
            throw StepFailure("The project has no .swiftlint.yml files, so the Config Map is empty.")
        }
        return tree
    }
}
