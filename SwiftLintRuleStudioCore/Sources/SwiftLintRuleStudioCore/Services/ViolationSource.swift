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

    /// `violations` with the fingerprints of their lines, for those whose file and line can be read.
    ///
    /// A file saved since `lintStart` may have other text in a line than SwiftLint saw there, so it counts as one that
    /// can't be read. Reads each file once, off the main actor.
    @concurrent
    static func fingerprinting(
        _ violations: [Violation],
        in workspaceFolder: URL,
        lintedSince lintStart: Date
    ) async -> [Violation] {
        var fingerprinted = violations
        for (filePath, indices) in Dictionary(grouping: violations.indices, by: { violations[$0].filePath }) {
            guard !Task.isCancelled else { return violations }
            // Looked up after reading, so that a file saved in between counts as well.
            guard let lines = lines(of: filePath, in: workspaceFolder),
                  let saved = modificationDate(of: filePath, in: workspaceFolder), saved < lintStart else {
                continue
            }
            var fingerprints: [Int: String] = [:]
            for index in indices {
                let line = violations[index].line
                guard lines.indices.contains(line - 1) else { continue }
                let known = fingerprints[line] ?? fingerprint(of: lines[line - 1])
                fingerprints[line] = known
                fingerprinted[index].lineFingerprint = known
            }
        }
        return fingerprinted
    }

    private static func file(at filePath: String, in workspaceFolder: URL?) -> URL? {
        filePath.hasPrefix("/") ? URL(fileURLWithPath: filePath) : workspaceFolder?.appendingPathComponent(filePath)
    }

    private static func modificationDate(of filePath: String, in workspaceFolder: URL) -> Date? {
        // Of the file a symbolic link leads to, since that has the text.
        let file = file(at: filePath, in: workspaceFolder)?.resolvingSymlinksInPath()
        return file.flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
    }

    /// The same for two lines of code that differ only in their indentation, or the space at their end.
    ///
    /// Not the text itself: every violation stores it, and a generated file can have thousands in one very long line.
    private static func fingerprint(of line: Substring) -> String {
        Data(line.trimmingCharacters(in: .whitespaces).utf8).sha256()
    }
}
