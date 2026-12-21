//
//  SwiftLintPaths.swift
//  SwiftLintRuleStudio
//
//  How SwiftLint 0.65.1 turns what a config names into the paths it walks and matches, copied
//  call by call: which of a path's spellings it ends up with decides what it excludes.
//

import Foundation

/// SwiftLint's own path steps (its `URL+SwiftLint.swift` and `Glob.swift`).
///
/// Two spellings of a path can name one file and still match differently: `/private/tmp/ws` and
/// `/tmp/ws`, or an accent as one character or as a letter and a mark. The steps are the same
/// Foundation calls in the same order, so they end in the same spelling.
nonisolated enum SwiftLintPaths {
    /// SwiftLint's `String.url(relativeTo:directoryHint:)`.
    static func url(
        _ path: String,
        relativeTo base: URL,
        directoryHint: URL.DirectoryHint = .inferFromPath
    ) -> URL {
        var base = base
        if isDirectory(base) {
            let name = base.lastPathComponent
            base.deleteLastPathComponent()
            base.append(path: name, directoryHint: .isDirectory)
        }
        return URL(filePath: path, directoryHint: directoryHint, relativeTo: base).standardizedFileURL
    }

    /// SwiftLint's `URL.relative(to:)`: `url` written again below `base`, as `base` is spelled.
    static func rebase(_ url: URL, onto base: URL) -> URL {
        let baseComponents = base.standardizedFileURL.pathComponents
        let components = url.standardizedFileURL.pathComponents
        let shared = zip(baseComponents, components).prefix { $0 == $1 }.count
        var result = base
        for _ in shared..<baseComponents.count {
            result.deleteLastPathComponent()
        }
        for component in components[shared...] {
            result.append(path: component)
        }
        return result
    }

    /// The folder SwiftLint reads the paths in the config at `config` relative to.
    static func folder(ofConfigAt config: URL, workingDirectory: URL) -> URL {
        let path = filepath(config)
        let folder = path[..<(path.lastIndex(of: "/") ?? path.startIndex)]
        return url(folder.isEmpty ? "/" : String(folder), relativeTo: workingDirectory, directoryHint: .isDirectory)
    }

    static func filepath(_ url: URL) -> String {
        url.withUnsafeFileSystemRepresentation { $0.map { String(cString: $0) } } ?? url.path
    }

    static func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: filepath(url), isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// SwiftLint's `URL.isSwiftFile`.
    static func isSwiftFile(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: filepath(url), isDirectory: &isDirectory)
            && !isDirectory.boolValue && url.pathExtension == "swift"
    }

    // MARK: - Globs

    /// SwiftLint's `Glob.resolveGlob(_:)`: what an `included` entry names on disk.
    static func resolveGlob(_ pattern: URL, workingDirectory: URL) -> [URL] {
        guard pattern.path.rangeOfCharacter(from: CharacterSet(charactersIn: "*?[]")) != nil else { return [pattern] }
        return expandGlobstar(pattern, workingDirectory: workingDirectory).flatMap { expanded -> [URL] in
            var found = glob_t()
            defer { globfree(&found) }
            guard glob(expanded.path, GLOB_TILDE | GLOB_BRACE | GLOB_MARK, nil, &found) == 0 else { return [] }
            return (0..<Int(found.gl_matchc)).compactMap { index in
                found.gl_pathv[index]
                    .flatMap { String(validatingCString: $0) }
                    .map { url($0, relativeTo: workingDirectory) }
            }
        }
    }

    /// SwiftLint's `Glob.expandGlobstar(pattern:)`: `**` as each folder below, links not entered.
    private static func expandGlobstar(_ pattern: URL, workingDirectory: URL) -> [URL] {
        guard pattern.path.contains("**") else { return [pattern] }
        var parts = filepath(pattern).components(separatedBy: "**")
        let start = url(parts.removeFirst(), relativeTo: workingDirectory, directoryHint: .isDirectory)
        guard FileManager.default.fileExists(atPath: filepath(start)) else { return [] }
        let listed = FileManager.default.enumerator(at: start, includingPropertiesForKeys: [.isDirectoryKey])
        let folders = (listed?.compactMap { $0 as? URL } ?? []).filter { folder in
            (try? folder.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
        }
        var results: [URL] = []
        var rest = parts.joined(separator: "**")
        if rest.isEmpty {
            results.append(start)
            rest = "*"
        }
        return results + ([start] + folders).flatMap { folder in
            expandGlobstar(folder.appending(path: rest), workingDirectory: workingDirectory)
        }
    }
}
