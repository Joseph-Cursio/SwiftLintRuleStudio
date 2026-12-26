//
//  ConfigMapPresenter+IgnoredRoot.swift
//  SwiftLintRuleStudio
//
//  What the Config Map says when SwiftLint drops the root configuration
//

import Foundation

extension ConfigMapPresenter {
    /// Says that SwiftLint uses its defaults in place of the root config and those it
    /// pulls in, and why. It names the ones SwiftLint fails on: a pulled-in one may have no
    /// row in the Config Tree to flag it on.
    static func ignoredRootNotice(in tree: ConfigTree) -> String? {
        if let cause = tree.rootAloneCause { return rootAloneNotice(in: tree, since: cause) }
        let names = tree.unreadableRootConfigs.map { $0.isRoot ? "the root config" : $0.displayName }
        let everyConfig = "the root config and every config it pulls in"
        guard !names.isEmpty else {
            guard let problem = tree.rootProblem else { return nil }
            let ignored = tree.rootGraph.count == 1 ? "the root config" : everyConfig
            return "SwiftLint ignores \(ignored)\(problem.dropsOnEveryRun ? "" : " on some runs") and starts from its "
                + "defaults. " + problem.plainExplanation
        }
        let ignored = tree.rootGraph.count == 1 ? "it" : everyConfig
        return "SwiftLint can't read \(list(names)), so it ignores \(ignored) and starts from its defaults."
    }

    /// The same, where SwiftLint then applies the root config by itself.
    private static func rootAloneNotice(in tree: ConfigTree, since cause: RootConfigAloneCause) -> String? {
        let names = tree.unreadableRootConfigs.map(\.displayName)
        // Not the files they name: a folder's own config that the root config pulls in still counts in its folder.
        let ignored = "parent_config and child_config in the root config"
        guard !names.isEmpty else {
            guard let problem = tree.rootProblem else { return nil }
            return "SwiftLint ignores \(ignored)\(problem.dropsOnEveryRun ? "" : " on some runs"). "
                + problem.plainExplanation + " "
                + cause.explanation(onEveryRun: problem.dropsOnEveryRun)
        }
        return "SwiftLint can't read \(list(names)), so it ignores \(ignored). "
            + cause.explanation(onEveryRun: true)
    }

    private static func list(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.joined() }
        return "\(names.dropLast().joined(separator: ", ")) and \(last)"
    }
}
