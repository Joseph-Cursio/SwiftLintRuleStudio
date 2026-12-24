//
//  SimulationWorkspace+PathPatterns.swift
//  SwiftLintRuleStudio
//
//  Comparing what the regexes in a rule's settings match in the workspace, and in the mirror, where a file has another
//  path.
//

import Foundation

extension SimulationWorkspace {
    /// Stops the simulation of `ruleId` where its settings say by a file's path whether it is for the file, and say
    /// something else for the copy: the mirror has other folders above the workspace, and a file in `/tmp`, `/var` or
    /// `/etc` has two paths. Call it once the rule is applied, with the same `parameterOverrides`.
    func checkPathPatterns(of ruleId: String, parameterOverrides: [String: AnyCodable]?) async throws {
        guard let workspaceRoot, let walk else { return }
        func patterns(_ workspacePath: String) -> [RulePathPatterns] {
            pathPatterns(of: ruleId, parameterOverrides: parameterOverrides, workspacePath: workspacePath)
        }
        // `${PWD}` stands for the path the workspace is open at, which may go through a link.
        let compared = zip(patterns(walk.workspace.path), patterns(root.path)).filter { !$0.0.isEmpty }
        guard !compared.isEmpty else { return }
        lintedFiles = try await PathPatternCheck(
            patterns: compared,
            workspaceRoot: workspaceRoot,
            openedAt: walk.workspace.path,
            root: root,
            mapping: pathMapping,
            countsCommandsOnly: ruleId == Self.disableCommandsRuleId,
            outsideEntryLimit: outsideEntryLimit
        ).run(walk: walk, lintedFiles: lintedFiles)
    }
}
