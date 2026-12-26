import Foundation
import SwiftLintCLISeam
import SwiftLintFramework

/// The root config and the configs it pulls in with `parent_config` and `child_config`, each checked by
/// ``InProcessConfiguration/checkedContents(of:)``.
struct CheckedFiles {
    /// The path of each config, there or not, as SwiftLint's file graph spells it.
    private(set) var fileGraph: Set<String>
    /// The text that was checked, by those paths, of the configs that are there.
    private(set) var contents: [String: String]

    /// Reads and checks `root` and its chain. SwiftLint will be given the root config's path as `loadedAs`, and
    /// `URL.cwd` must be the folder it will run in.
    init(root: URL, loadedAs: URL) throws {
        let (text, dict) = try InProcessConfiguration.checkedContents(of: root)
        let path = Self.graphPath(of: loadedAs.filepath, relativeTo: URL.cwd.filepath)
        fileGraph = [path]
        contents = [path: text]
        try addReferences(of: dict, at: path)
    }

    /// Adds the configs `dict` names under `parent_config`/`child_config`, and theirs in turn.
    /// `path` is where `dict` was read from, as SwiftLint's file graph spells it.
    ///
    /// The sandboxed app has no network access, so for a remote config SwiftLint falls back to the
    /// copy that an earlier `swiftlint` run left in the workspace. That copy is what is checked.
    /// `isRemote` says that `dict` is one: SwiftLint won't have it name a local config.
    private mutating func addReferences(of dict: [String: Any], at path: String, isRemote: Bool = false) throws {
        for key in ["parent_config", "child_config"] {
            guard let reference = dict[key] as? String else { continue }
            // SwiftLint's own test for a remote config; `http-base.yml` is a local file.
            let namesRemote = reference.hasPrefix("http://") || reference.hasPrefix("https://")
            guard namesRemote || !isRemote else { continue }
            // The folder as SwiftLint's `Vertex.rootDirectory` takes it.
            // swiftlint:disable:next legacy_objc_type - matches SwiftLint's own NSString path handling
            let folder = (path as NSString).deletingLastPathComponent
            let referencedPath = namesRemote
                ? RemoteConfigCache.url(for: reference, in: URL.cwd).filepath
                : Self.graphPath(of: reference, relativeTo: folder)
            guard fileGraph.insert(referencedPath).inserted,
                  FileManager.default.fileExists(atPath: referencedPath) else { continue }
            let (text, referencedDict) = try InProcessConfiguration
                .checkedContents(of: URL(fileURLWithPath: referencedPath))
            contents[referencedPath] = text
            try addReferences(of: referencedDict, at: referencedPath, isRemote: namesRemote)
        }
    }

    /// `reference` as SwiftLint's file graph spells a config it names from `folder`
    /// (`Configuration.FileGraph.Vertex`), which is how its nested-config search compares them.
    private static func graphPath(of reference: String, relativeTo folder: String) -> String {
        reference.url(relativeTo: folder.url(directoryHint: .isDirectory), directoryHint: .notDirectory).filepath
    }
}
