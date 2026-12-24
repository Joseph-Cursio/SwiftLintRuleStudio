//
//  RootConfigurationRejection.swift
//  SwiftLintRuleStudio
//
//  Why SwiftLint drops a workspace's configuration and lints with its defaults.
//

import Foundation

/// Why SwiftLint drops the whole root configuration, the workspace's own config and those it pulls in, and
/// lints with its defaults instead. Configs are named by their paths.
nonisolated enum RootConfigurationRejection: Equatable, Sendable {
    /// The workspace's own config isn't YAML, or can't be opened.
    case unreadable(String)
    /// Each one is the parent of the next, and the last of the first, whichever of the two names the other.
    case cycle([String])
    case severalParents(String, parents: [String])
    case severalChildren(String, children: [String])
    /// Two configs name each other, and SwiftLint drops the configuration on some runs, or on all (see
    /// ``ConfigReferenceGraph/add(parent:child:namedBy:in:remote:)``).
    case namedBothWays([String], onEveryRun: Bool)
    /// A pulled-in config has `only_rules` beside `opt_in_rules` or `disabled_rules`. The app repairs the
    /// workspace's own when it saves, but never touches this one.
    case onlyRulesConflict(String)
    /// A config has settings for the rule under more than one of its names.
    case rule(String, configuredTwiceIn: String)
    /// A remote config names a local one, as `local`. It can pull in only other remote ones.
    case remoteNamesLocal(String, local: String)
    /// A remote config that SwiftLint couldn't fetch when it last linted, and has no copy of. The files may be as they
    /// should be: see ``RemoteConfigFetches``.
    case notFetched(String)

    /// Whether SwiftLint drops the configuration every time it runs.
    var dropsOnEveryRun: Bool {
        if case .namedBothWays(_, let onEveryRun) = self { return onEveryRun }
        return true
    }

    /// The reason as a sentence, with each path as a config in `workspaceRoot` would name it, and each remote config
    /// as `writtenAddresses` has it.
    func explanation(from workspaceRoot: String, writtenAddresses: [String: String] = [:]) -> String {
        let root = URL(fileURLWithPath: workspaceRoot, isDirectory: true)
        func name(_ path: String) -> String {
            writtenAddresses[path] ?? ConfigTreeDiscovery.path(of: URL(fileURLWithPath: path), from: root)
        }
        func names(_ paths: [String]) -> String {
            let all = paths.map(name)
            guard let last = all.last, all.count > 1 else { return all.joined() }
            return all.dropLast().joined(separator: ", ") + " and " + last
        }
        switch self {
        case .unreadable(let path):
            return "\(name(path)) can't be opened, or isn't valid YAML."

        case .cycle(let paths):
            return names(paths) + (paths.count > 1 ? " pull each other in, in a circle," : " pulls in itself")
                + " with `parent_config` or `child_config`."

        case let .severalParents(child, parents):
            return "\(name(child)) has more than one parent, \(names(parents)), counting each config that names it "
                + "in `child_config`. SwiftLint allows one."

        case let .severalChildren(parent, children):
            return "\(name(parent)) has more than one child, \(names(children)), counting each config that names it "
                + "in `parent_config`. SwiftLint allows one."

        case let .namedBothWays(paths, onEveryRun):
            return "\(names(paths)) name each other, as parent and child, which SwiftLint takes for two "
                + "references\(onEveryRun ? "" : " on some runs")."

        case .onlyRulesConflict(let path):
            return "\(name(path)) has `only_rules` together with `opt_in_rules` or `disabled_rules`."

        case let .rule(rule, path):
            return "\(name(path)) has settings for `\(rule)` under more than one of its names."

        case let .remoteNamesLocal(remote, local):
            return "\(name(remote)) pulls in \(local), a local file, with `parent_config` or `child_config`. "
                + "SwiftLint lets a remote configuration pull in only other remote ones."

        case .notFetched(let address):
            return "SwiftLint couldn't fetch \(name(address)) when it last linted here, or couldn't save it, "
                + "and has no copy from before."
        }
    }
}
