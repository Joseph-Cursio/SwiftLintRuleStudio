//
//  UnusableNestedConfigError.swift
//  SwiftLintRuleStudio
//
//  A simulation that failed for a nested config SwiftLint stops on.
//

import Foundation
import SwiftLintCLISeam

/// A simulation that failed as SwiftLint stops on a nested config, whichever rule is on.
nonisolated struct UnusableNestedConfigError: LocalizedError, Sendable {
    /// The configs it may be: more than one when several have the problem SwiftLint gave.
    let configs: [UnusableNestedConfig]
    let workspaceRoot: URL

    var errorDescription: String? {
        let names = configs.map { ConfigTreeDiscovery.path(of: $0.source, from: workspaceRoot) }
        let file = names.count == 1 ? names[0] : "one of these files: \(names.joined(separator: ", "))"
        let problem = switch configs.first?.problem {
        case .onlyRulesConflict: "It has `only_rules` together with `opt_in_rules` or `disabled_rules`."
        case .ruleConfiguredTwice(let rule): "It has settings for `\(rule)` under more than one of the rule's names."
        case .notUTF8: "It isn't UTF-8 text."
        case .unusableKey: "It has a list or a mapping where a key should be."
        case .nestedTooDeep: "Its lists and mappings are nested too deeply."
        case .notYAML, nil: "It isn't valid YAML."
        }
        return "SwiftLint stops with an error on \(file), so there is nothing to simulate. \(problem) "
            + "Fix that to simulate."
    }
}

extension SimulationWorkspace {
    /// The error for the user when a lint of the mirror failed with `error` because of an unusable nested
    /// config, or nil when that isn't why.
    func unusableConfigError(explaining error: any Error) -> UnusableNestedConfigError? {
        guard let workspaceRoot else { return nil }
        var unusable = configs.filter { $0.unusable != nil }
        if let file = (error as? any ConfigurationFileError)?.configurationFile {
            // The mirror's copy, perhaps through a link or in other letter case.
            guard let identity = Self.identity(of: file) else { return nil }
            unusable.removeAll { Self.identity(of: root.appendingPathComponent($0.relativePath)) != identity }
        } else {
            let message = error.localizedDescription
            unusable.removeAll { $0.unusable?.isReason(in: message) != true }
        }
        // One above several folders outside the workspace is in the mirror once for each.
        var seen: Set<URL> = []
        let named = unusable.compactMap(\.unusable).filter { seen.insert($0.source).inserted }
        guard !named.isEmpty else { return nil }
        return UnusableNestedConfigError(
            configs: named,
            workspaceRoot: URL(fileURLWithPath: workspaceRoot, isDirectory: true)
        )
    }

    /// The file at `url` on disk, whichever path leads to it, or nil when there is none.
    nonisolated private static func identity(of url: URL) -> [UInt64]? {
        var info = stat()
        guard stat(url.path, &info) == 0 else { return nil }
        return [UInt64(bitPattern: Int64(info.st_dev)), info.st_ino]
    }
}
