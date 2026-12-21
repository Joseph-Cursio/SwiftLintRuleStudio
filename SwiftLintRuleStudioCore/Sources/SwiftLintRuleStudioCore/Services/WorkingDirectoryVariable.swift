//
//  WorkingDirectoryVariable.swift
//  SwiftLintRuleStudio
//

import Foundation

/// `${PWD}` in a config's paths. SwiftLint fills it in with the folder it runs in, the
/// workspace, whichever config writes it: `${PWD}/Generated` in `../Shared/base.yml` is the
/// workspace's `Generated`, not `../Shared/Generated`.
nonisolated enum WorkingDirectoryVariable {
    static let reference = "${PWD}"

    /// Whether `path` starts with it, or is it.
    static func starts(_ path: String) -> Bool {
        path == reference || path.hasPrefix(reference + "/")
    }

    /// `path`, written in a config read relative to `folder`, and the folder it's relative to
    /// once a `${PWD}` it starts with is filled in: `Generated` in `workspaceRoot` for
    /// `${PWD}/Generated`, and `.` there for `${PWD}` alone. Any other path is returned as it is.
    static func expand(_ path: String, in folder: URL, workspaceRoot: URL) -> (path: String, folder: URL) {
        guard starts(path) else { return (path, folder) }
        let rest = path.dropFirst(reference.count).drop { $0 == "/" }
        return (rest.isEmpty ? "." : String(rest), workspaceRoot)
    }
}
