import Foundation
import SwiftLintFramework
@testable import SwiftLintInProcessBackend
import Testing

/// Two configs further down a chain can name each other, one as its parent and one as its child. SwiftLint took that
/// for a conflict or crashed, depending on how the paths of the two hashed (#352).
struct ConfigsNamingEachOtherTests {
    private static let disabling = "disabled_rules: [todo]\n"

    /// A config's text by its path. `name` is part of every path but the root config's: each name hashes differently.
    private static func local(_ name: String) -> [String: String] {
        [
            ".swiftlint.yml": "parent_config: \(name)/one.yml\n",
            "\(name)/one.yml": "parent_config: two.yml\n",
            "\(name)/two.yml": "parent_config: three.yml\n",
            "\(name)/three.yml": "child_config: two.yml\n" + disabling,
        ]
    }

    /// The same with remote configs, of which an earlier `swiftlint` run left copies.
    private static func remote(_ name: String) -> [String: String] {
        let address = "http://127.0.0.1:9/\(name)"
        let copy = ".swiftlint/RemoteConfigCache/v1/http___127.0.0.1_9_\(name)"
        return [
            ".swiftlint.yml": "parent_config: \(address)-one.yml\n",
            "\(copy)-one.yml.yml": "parent_config: \(address)-two.yml\n",
            "\(copy)-two.yml.yml": "child_config: \(address)-one.yml\n" + disabling,
        ]
    }

    @Test("SwiftLint uses them every time", arguments: [false, true])
    func usesThemEveryTime(isRemote: Bool) throws {
        SwiftLintInProcessActor.prepare()
        for number in 1...40 {
            let workspace = FileManager.default.temporaryDirectory
                .appendingPathComponent("ConfigsNamingEachOther-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: workspace) }
            let files = isRemote ? Self.remote("base\(number)") : Self.local("base\(number)")
            for (path, text) in files {
                let file = workspace.appendingPathComponent(path)
                try FileManager.default.createDirectory(
                    at: file.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try text.write(to: file, atomically: true, encoding: .utf8)
            }
            let configuration = try CurrentWorkingDirectory.$url.withValue(workspace) {
                try SwiftLintInProcessActor.withConfigurationCaches {
                    try InProcessConfiguration.root(configPath: nil, workspacePath: workspace).configuration
                }
            }
            #expect(!configuration.rules.contains { type(of: $0).identifier == "todo" }, "base\(number)")
        }
    }
}
