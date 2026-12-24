//
//  WorkspaceMirrorPlan+PulledInConfigs.swift
//  SwiftLintRuleStudio
//
//  Telling where SwiftLint applies a config the root one pulls in once more, as a folder's own.
//

import Foundation

nonisolated extension WorkspaceMirrorPlan {
    /// The name the copy of a pulled-in `.swiftlint.yml` gets where SwiftLint must not find it by its own.
    static let pulledInConfigName = ".swiftlint-rule-studio-pulled-in.yml"

    /// Has SwiftLint pass over the copy of each `.swiftlint.yml` the root config pulls in, or apply it, as it does
    /// the real one.
    ///
    /// SwiftLint looking for a file's nested config passes over those that make up the configuration, which it knows
    /// by their paths. One it finds by another path it applies again: through a link, or in another case. In `/tmp`,
    /// `/var` and `/etc` it does too, knowing the config by the path without `/private` and finding the files in a
    /// folder it lists by the one with it. The mirror is there only when the workspace is, whatever the config.
    ///
    /// The copy that is pulled in also has the rule turned on, which the one applied again mustn't. So where SwiftLint
    /// always applies the config again, the copy that is pulled in gets another name, and its own is for one as the
    /// user has it. Where SwiftLint does so for some files only, one copy can't do both. If the copy is found just as
    /// the config is, that matters only to the rules the config turns off (see ``partlyAppliedConfigs``).
    mutating func settlePulledInConfigs(_ scope: MirrorScope, outsideEntryLimit limit: Int) throws {
        let nestable = scope.referencedConfigs.filter {
            $0.source.lastPathComponent == ConfigTreeDiscovery.configFileName
        }
        for config in nestable {
            let folder = config.source.deletingLastPathComponent()
            // By the path the configuration names it by, which may go through a link in the workspace.
            let isInPrivate = MirrorPaths.hasTwoSpellings(folder.path)
            let turnsRulesOff = RawConfigKeys.read(config.source)?.turnsRulesOff != false
            let isApart = isInPrivate != scope.isUnderPrivate
            // Else the copy is found just as the config is, and does no harm where it is applied again.
            guard isApart || turnsRulesOff else { continue }
            try findLintedFiles(scope, outsideEntryLimit: limit)
            guard let lintedFiles else {
                let real = MirrorPaths.unprivate(StoredSpelling.realPath(of: folder) ?? folder.path)
                guard isApart || isInPrivate || real != folder.path, holdsFiles(below: real) else { continue }
                try applyToSome(config, isApart: isApart)
                continue
            }
            let uses = PulledInConfigUses(of: config.source, for: lintedFiles, scope: scope)
            if uses.isAppliedAgain, !uses.isPassedOver {
                rename(config, isAppliedAgain: true)
            } else if uses.isAppliedAgain {
                // Found by a link or in another case it is in the mirror too, but only here by `/private`.
                let isFoundApart = isApart && (scope.isUnderPrivate || uses.isAppliedForPrivate)
                if isFoundApart || turnsRulesOff { try applyToSome(config, isApart: isFoundApart) }
            } else if uses.isPassedOver, isApart, scope.isUnderPrivate {
                rename(config, isAppliedAgain: false)
            }
        }
    }

    private mutating func findLintedFiles(_ scope: MirrorScope, outsideEntryLimit limit: Int) throws {
        if lintedFiles == nil { lintedFiles = retracedFiles }
        if lintedFiles == nil, case .finds(let found) = try scope.walk.run(outsideEntryLimit: limit) {
            lintedFiles = found.files
        }
    }

    /// Stops the simulation, or only that of a rule `config` turns off where SwiftLint finds the copy as it does the
    /// config.
    private mutating func applyToSome(_ config: File, isApart: Bool) throws {
        guard !isApart else { throw MirrorUnsupportedSetupError.appliedToSome(config.source.path) }
        partlyAppliedConfigs.insert(config.path)
    }

    private mutating func rename(_ config: File, isAppliedAgain: Bool) {
        let path = (config.path.split(separator: "/").dropLast().map(String.init) + [Self.pulledInConfigName])
            .joined(separator: "/")
        configs.removeAll { $0.path == config.path }
        configs.append(File(source: config.source, path: path))
        if isAppliedAgain { configs.append(config) }
        referencedConfigPaths.remove(config.path)
        referencedConfigPaths.insert(path)
        renamedConfigs.insert(config.source.path)
    }

    /// Whether the mirror has files from below `folder`, that of a config the root one pulls in.
    private func holdsFiles(below folder: String) -> Bool {
        MirrorRegions.isInside(folder, workspaceRoot) || externalFolders.contains {
            MirrorRegions.isInside($0.original.path, folder) || MirrorRegions.isInside(folder, $0.original.path)
        }
    }
}
