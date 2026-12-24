//
//  PulledInConfigUses.swift
//  SwiftLintRuleStudio
//
//  Whether SwiftLint applies a config the root one pulls in once more, as a folder's own.
//

import Foundation

/// What SwiftLint does with a config the root one pulls in when it looks for the nested configs of files.
nonisolated struct PulledInConfigUses {
    /// Whether it finds the config by a path it doesn't know it by, and applies it to a file once more.
    private(set) var isAppliedAgain = false
    /// Whether that is so for the `/private` in the path.
    private(set) var isAppliedForPrivate = false
    /// Whether it finds the config by the path it knows it by, and goes on.
    private(set) var isPassedOver = false

    /// `files` are the paths SwiftLint has for those it lints.
    init(of config: URL, for files: [String], scope: MirrorScope) {
        let holder = config.deletingLastPathComponent()
        let holderPath = StoredSpelling.realPath(of: holder)
        var holders: [String: String?] = [:]
        /// The real path of `folder`, if a config is in it.
        func realHolder(_ folder: String) -> String? {
            if let known = holders[folder] { return known }
            let url = URL(fileURLWithPath: folder)
            let nested = url.appendingPathComponent(ConfigTreeDiscovery.configFileName).path
            let real = FileManager.default.fileExists(atPath: nested) ? StoredSpelling.realPath(of: url) : nil
            holders[folder] = .some(real)
            return real
        }
        for start in Set(files.map { URL(fileURLWithPath: $0).deletingLastPathComponent().path }) {
            var folder = start
            while folder != "/", folder != scope.workspaceRoot || scope.looksAboveWorkspace {
                if let real = realHolder(folder) {
                    let isThisOne = real == holderPath
                    let separator = folder.hasSuffix("/") ? "" : "/"
                    let isKnown = scope.configGraph.contains(folder + separator + ConfigTreeDiscovery.configFileName)
                    if isKnown {
                        isPassedOver = isPassedOver || isThisOne
                    } else {
                        isAppliedAgain = isAppliedAgain || isThisOne
                        let isHidden = MirrorPaths.unprivate(folder) != folder
                        isAppliedForPrivate = isAppliedForPrivate || (isThisOne && isHidden)
                        break
                    }
                }
                let parent = folder[..<(folder.lastIndex(of: "/") ?? folder.startIndex)]
                folder = parent.isEmpty ? "/" : String(parent)
            }
        }
    }
}
