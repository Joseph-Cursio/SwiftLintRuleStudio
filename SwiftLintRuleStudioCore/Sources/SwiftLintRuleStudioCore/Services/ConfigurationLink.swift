//
//  ConfigurationLink.swift
//  SwiftLintRuleStudio
//
//  Where a configuration that is a symlink leads. A save writes there, and leaves the link.
//

import Foundation

/// Tells where a configuration that is a symlink leads.
nonisolated public enum ConfigurationLink {
    /// The file a save changes in place of `config`, or makes if it is missing: nil when `config` isn't a link, or
    /// its links go round for ever.
    ///
    /// Only the file itself counts. A project opened through a link to its folder has a config of its own.
    public static func destination(of config: URL) -> URL? {
        guard (try? FileManager.default.destinationOfSymbolicLink(atPath: config.path)) != nil,
              let file = file(from: config.path) else {
            return nil
        }
        return URL(fileURLWithPath: file)
    }

    /// The file `start` leads to through links, which may be missing; nil when the links go round for ever.
    static func file(from start: String) -> String? {
        var path = inRealFolder(start)
        // One look more than the links the system follows, to see that the last leads to a file.
        for _ in 0...MAXSYMLINKS {
            guard let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: path) else {
                return path
            }
            let folder = URL(fileURLWithPath: path).deletingLastPathComponent().path
            path = inRealFolder(destination.hasPrefix("/") ? destination : folder + "/" + destination)
        }
        return nil
    }

    /// `path` with the folder holding the file by its real path, and the file, not followed when it is a
    /// link, by its own name: each as the disk spells it.
    private static func inRealFolder(_ path: String) -> String {
        let file = URL(fileURLWithPath: path)
        guard let real = realpath(file.deletingLastPathComponent().path, nil) else { return path }
        defer { free(real) }
        return MirrorPaths.asOnDisk([file.lastPathComponent], under: String(cString: real))
    }
}
