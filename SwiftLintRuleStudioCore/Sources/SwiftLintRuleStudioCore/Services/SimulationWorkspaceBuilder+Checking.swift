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
    /// The mirror is elsewhere, so a path there differs in the part above the workspace, and so may an
    /// exclusion as the mirror writes it: SwiftLint matching one can come out differently.
    /// ``WorkspaceMirrorPlan`` asks for the check where it took more than the configs to tell that SwiftLint
    /// gets out of a loop.
    /// `missingLink` is what the mirror leaves out, if it does (``WorkspaceMirrorPlan/missingLink``).
    nonisolated static func check(
        mirrorAt root: URL,
        mapping: MirrorPathMapping,
        lints expected: [String],
        missingLink: MirrorHosted.FolderLink?,
        outsideEntryLimit: Int
    ) throws {
        let walk = try MirrorScope.walk(
            ofMirrorAt: root,
            rootConfig: root.appendingPathComponent(ConfigTreeDiscovery.configFileName)
        )
        if case .finds(let found) = try walk.run(outsideEntryLimit: outsideEntryLimit) {
            let originals = mapping.originals(of: found.files)
            let files = found.files.flatMap { originals[$0] ?? [] }.map(SwiftLintFileWalk.key)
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
