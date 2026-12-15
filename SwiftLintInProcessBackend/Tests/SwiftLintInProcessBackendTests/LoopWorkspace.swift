import Foundation
import SwiftLintCore
@testable import SwiftLintInProcessBackend

/// A workspace with `Sources/A.swift`, `App/Feature/B.swift`, and — unless `loop` is nil — a
/// link at `loop` back to the workspace's root. With `underPrivate`, it is spelled by its real
/// path, under `/private`, as an open panel gives a folder in `/tmp` or `/var`.
struct LoopWorkspace {
    let root: URL
    let config: URL

    init(config yaml: String, loop: String? = "Sources/loop", underPrivate: Bool = false) throws {
        var temporary = FileManager.default.temporaryDirectory
        if underPrivate, let real = realpath(temporary.path, nil) {
            defer { free(real) }
            temporary = URL(fileURLWithPath: String(cString: real), isDirectory: true)
        }
        root = temporary.appendingPathComponent("slintloop-\(UUID().uuidString)", isDirectory: true)
        config = root.appendingPathComponent(".swiftlint.yml")
        try folder("Sources")
        try folder("App/Feature")
        try "class foo {}\n".write(
            to: root.appendingPathComponent("Sources/A.swift"), atomically: true, encoding: .utf8
        )
        try "let value = 1\n".write(
            to: root.appendingPathComponent("App/Feature/B.swift"), atomically: true, encoding: .utf8
        )
        try yaml.write(to: config, atomically: true, encoding: .utf8)
        if let loop {
            try link(loop, to: "..")
        }
    }

    func folder(_ path: String) throws {
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent(path), withIntermediateDirectories: true
        )
    }

    func link(_ path: String, to destination: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try FileManager.default.createSymbolicLink(atPath: url.path, withDestinationPath: destination)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }

    /// The check as a lint makes it: in the workspace, where SwiftLint spells `excluded` from.
    func check() throws {
        SwiftLintInProcessActor.prepare()
        try CurrentWorkingDirectory.$url.withValue(root) {
            let configuration = try InProcessConfiguration.root(configPath: config, workspacePath: root).configuration
            try SymlinkLoopCheck.check(configuration, workspacePath: root)
        }
    }
}

extension SymlinkLoopError {
    static func loop(_ link: String, exclusion: Exclusion?) -> Self {
        Self(links: [link], exclusion: exclusion)
    }
}
