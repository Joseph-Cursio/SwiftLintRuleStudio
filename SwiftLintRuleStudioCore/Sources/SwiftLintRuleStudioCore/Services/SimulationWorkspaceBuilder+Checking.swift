//
//  SimulationWorkspaceBuilder+Checking.swift
//  SwiftLintRuleStudio
//
//  Checking that SwiftLint lints the same files in a mirror as in the workspace.
//

import Foundation

extension SimulationWorkspaceBuilder {
    /// Refuses the mirror at `root` when SwiftLint wouldn't lint there the copies of `expected`,
    /// the files it lints in the workspace.
    ///
    /// The mirror is elsewhere, so a path there differs in the part above the workspace, and
    /// SwiftLint matching an exclusion can come out differently: it looks at less of a path that
    /// holds an emoji or an accent (see ``SwiftLintFilenameMatcher``). ``WorkspaceMirrorPlan`` asks
    /// for the check where it took more than the configs to tell that SwiftLint gets out of a loop.
    /// `missingLink` is what the mirror leaves out, if it does (``WorkspaceMirrorPlan/missingLink``).
    nonisolated static func check(
        mirrorAt root: URL,
        mapping: MirrorPathMapping,
        lints expected: [String],
        missingLink: MirrorHosted.FolderLink?,
        outsideEntryLimit: Int
    ) throws {
        let scope = try MirrorScope.make(
            workspaceRoot: root,
            rootConfig: root.appendingPathComponent(ConfigTreeDiscovery.configFileName)
        )
        if case .finds(let found) = try scope.walk.run(outsideEntryLimit: outsideEntryLimit) {
            let files = found.files.map { SwiftLintFileWalk.key(mapping.originalPath(of: $0) ?? $0) }
            if files.sorted() == expected.map(SwiftLintFileWalk.key).sorted() { return }
        }
        throw missingLink?.refusal ?? MirrorUnsupportedSetupError(
            reason: "SwiftLint matches this workspace's paths against `excluded` differently in a copy of it, "
                + "so it would lint other files there than here."
        )
    }

    /// ``check(mirrorAt:mapping:lints:missingLink:outsideEntryLimit:)`` off the main actor.
    @concurrent
    nonisolated static func checkOffMainActor(
        mirrorAt root: URL,
        mapping: MirrorPathMapping,
        lints expected: [String],
        missingLink: MirrorHosted.FolderLink?,
        outsideEntryLimit: Int
    ) async throws {
        try check(
            mirrorAt: root,
            mapping: mapping,
            lints: expected,
            missingLink: missingLink,
            outsideEntryLimit: outsideEntryLimit
        )
    }
}
