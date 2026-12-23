import Foundation
import SwiftLintFramework

/// The configurations the nested `.swiftlint.yml` files beneath a workspace give its files.
///
/// `Configuration.configuration(for:)` finds and reads them itself, but in a way that ends the
/// process, here the app, on any error. Checking each file first isn't enough: an editor may save
/// half-typed YAML between the check and SwiftLint's own reading of the file. So this retraces
/// SwiftLint's search, checks what it finds, and has SwiftLint read copies of exactly the text
/// that passed.
struct NestedConfigurations {
    private let root: Configuration
    /// The checked text of each nested config the search reached.
    private var texts: [URL: String] = [:]
    /// The nested config for the files in each folder searched. Nil where `root` alone applies.
    private var configFiles: [URL: URL?] = [:]

    /// Finds and checks the nested configs SwiftLint will apply to `files`, retracing its search in
    /// `configuration(for:)` step by step. From each file's folder, spelled as SwiftLint's file
    /// walk spelled it, the search goes up one folder at a time:
    ///
    /// - It stops at `root`'s root directory, the workspace.
    /// - It passes over a `.swiftlint.yml` in `fileGraph`; `InProcessConfiguration.root` has
    ///   checked those.
    /// - It takes the first other `.swiftlint.yml` it meets, and stops.
    /// - Otherwise it goes on up to `/`.
    ///
    /// Since the folders are spelled as the walk spelled them, an `included` folder that is a
    /// link is searched through the link, not its target. In a workspace under `/private`, the
    /// walk can drop that prefix, so the search never meets the workspace and goes on above it.
    ///
    /// `root` and `fileGraph` must come from ``InProcessConfiguration/root(configPath:workspacePath:onlyRule:)``.
    init(for files: [SwiftLintFile], root: Configuration, fileGraph: Set<String>) throws {
        self.root = root
        for file in files {
            guard var folder = file.path?.deletingLastPathComponent() else { continue }
            var passed: [URL] = []
            var found: URL?
            while folder != root.rootDirectory {
                if let known = configFiles[folder] {
                    found = known
                    break
                }
                passed.append(folder)
                let candidate = folder.appending(path: Configuration.defaultFileName, directoryHint: .notDirectory)
                if candidate.exists, !fileGraph.contains(candidate.filepath) {
                    texts[candidate] = try InProcessConfiguration.checkedContents(of: candidate).text
                    found = candidate
                    break
                }
                guard folder.path != "/" else { break }
                folder = folder.deletingLastPathComponent()
            }
            for passedFolder in passed {
                configFiles.updateValue(found, forKey: passedFolder)
            }
        }
    }

    /// The configuration for each of `files`, which must be those this was made for: `root`, merged
    /// with the file's nested config when it has one.
    ///
    /// SwiftLint alone can merge two configurations, and does it only for a nested config it finds
    /// beside a file. Each copy therefore gets a folder of its own, and SwiftLint is asked about a
    /// file there. A nested config's `included` and `excluded` then name paths in that folder, but
    /// nothing reads those: SwiftLint walks the files by the root's.
    ///
    /// Call this with SwiftLint's configuration caches held and `URL.cwd` overridden, as for
    /// ``InProcessConfiguration/root(configPath:workspacePath:onlyRule:)``.
    func configurations(for files: [SwiftLintFile]) throws -> [Configuration] {
        guard !texts.isEmpty else { return files.map { _ in root } }
        let copies = FileManager.default.temporaryDirectory
            .appending(path: "NestedConfigurations-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: copies) }

        var merged: [URL: Configuration] = [:]
        for (index, (config, text)) in texts.enumerated() {
            let folder = copies.appending(path: "\(index)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try text.write(
                to: folder.appending(path: Configuration.defaultFileName, directoryHint: .notDirectory),
                atomically: true,
                encoding: .utf8
            )
            let file = SwiftLintFile(pathDeferringReading: folder.appending(path: "File.swift"))
            merged[config] = root.configuration(for: file)
        }
        return files.map { file in
            guard let folder = file.path?.deletingLastPathComponent(),
                  case let config?? = configFiles[folder] else { return root }
            return merged[config] ?? root
        }
    }
}
