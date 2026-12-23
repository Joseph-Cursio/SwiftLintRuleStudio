//
//  ViolationSource.swift
//  SwiftLintRuleStudio
//
//  The source code violations are in
//

import Foundation

/// Reads the lines of code that violations are in.
nonisolated public enum ViolationSource {
    /// The lines of a violation's file, numbered as SwiftLint numbers them, or nil when it can't be read.
    ///
    /// Analysis stores a path relative to the workspace for a file inside it, and an absolute
    /// path for any other.
    public static func lines(of filePath: String, in workspaceFolder: URL?) -> [Substring]? {
        guard let file = file(at: filePath, in: workspaceFolder),
              let content = try? String(contentsOf: file, encoding: .utf8) else {
            return nil
        }
        // SwiftLint counts a Windows line ending as two, and Unicode's other line separators not at all.
        return content.unicodeScalars
            .split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r" }
            .map(Substring.init)
    }

    private static func file(at filePath: String, in workspaceFolder: URL?) -> URL? {
        filePath.hasPrefix("/") ? URL(fileURLWithPath: filePath) : workspaceFolder?.appendingPathComponent(filePath)
    }
}
