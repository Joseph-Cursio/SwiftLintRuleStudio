//
//  MirrorScope+Testing.swift
//  SwiftLintRuleStudioCoreTests
//
//  A scope as it would be for the same workspace outside /private, which a test's temp folder
//  never is.
//

@testable import SwiftLintRuleStudioCore

extension MirrorScope {
    /// This scope with ``isUnderPrivate`` set to `isUnderPrivate`. Its ``walk`` still reads the
    /// real folders, so a loop only that settles needs a workspace that is really outside.
    func underPrivate(_ isUnderPrivate: Bool) -> MirrorScope {
        MirrorScope(
            workspaceRoot: workspaceRoot,
            anchor: anchor,
            lintRoot: lintRoot,
            rootConfig: rootConfig,
            mutualReferences: mutualReferences,
            reach: reach,
            walkRoots: walkRoots,
            includedFiles: includedFiles,
            hosted: hosted,
            walk: walk,
            referencedConfigs: referencedConfigs,
            configGraph: configGraph,
            exclusions: exclusions,
            excludedPatterns: excludedPatterns,
            readings: isUnderPrivate ? readings : MirrorEntryReadings(dataVolume: readings.dataVolume),
            isUnderPrivate: isUnderPrivate,
            isSpelledApart: isSpelledApart
        )
    }
}
