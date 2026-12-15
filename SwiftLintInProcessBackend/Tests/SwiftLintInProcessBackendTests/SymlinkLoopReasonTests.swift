import Foundation
@testable import SwiftLintInProcessBackend
import Testing

/// Workspaces with a loop, beyond the plain link to a folder above: issue #118's setups A to D,
/// and others where the link to name, or an exclusion that works, isn't the obvious one. Each
/// has `Sources/A.swift`, `App/B.swift` and `T/Sub/S.swift`.
enum LoopSetup: String, CaseIterable, Codable, Sendable, CustomTestStringConvertible {
    /// A: `App/Lnk` is on the way round, but leads into `T`, which doesn't hold it.
    case linkOnTheWay
    /// B: the same, with the loop in a folder of its own.
    case linkOnTheWayToDeeperLoop
    /// C: a link to the folder an `included` walk starts from.
    case linkToIncludedFolder
    /// D: a link out of the `included` folder, to the workspace.
    case linkAboveIncludedFolder
    case linkAboveDeeperIncludedFolder
    /// Neither link leads to a folder that holds it: only the two together loop.
    case twoLinks
    /// The folder holding the link also holds one `included` names.
    case holderOfIncludedFolder
    case topLevelLink
    case plain

    var testDescription: String { rawValue }

    var included: [String] {
        switch self {
        case .linkToIncludedFolder, .linkAboveIncludedFolder: ["Sources"]
        case .linkAboveDeeperIncludedFolder: ["T/Sub"]
        case .holderOfIncludedFolder: [".", "T/Sub"]
        case .linkOnTheWay, .linkOnTheWayToDeeperLoop, .twoLinks, .topLevelLink, .plain: []
        }
    }

    var links: [(path: String, destination: String)] {
        switch self {
        case .linkOnTheWay: [("App/Lnk", "../T"), ("T/loop", "..")]
        case .linkOnTheWayToDeeperLoop: [("App/Lnk", "../T"), ("T/Sub/loop", "../..")]
        case .linkToIncludedFolder: [("Sources/loop", ".")]
        case .linkAboveIncludedFolder, .plain: [("Sources/loop", "..")]
        case .linkAboveDeeperIncludedFolder: [("T/Sub/loop", "../..")]
        case .twoLinks: [("App/x", "../T"), ("T/y", "../App")]
        case .holderOfIncludedFolder: [("T/loop", "..")]
        case .topLevelLink: [("loop", ".")]
        }
    }

    /// The links the reason should name.
    var named: [String] {
        switch self {
        case .linkOnTheWay, .holderOfIncludedFolder: ["T/loop"]
        case .linkOnTheWayToDeeperLoop, .linkAboveDeeperIncludedFolder: ["T/Sub/loop"]
        case .linkToIncludedFolder, .linkAboveIncludedFolder, .plain: ["Sources/loop"]
        case .twoLinks: ["App/x", "T/y"]
        case .topLevelLink: ["loop"]
        }
    }

    /// The exclusion the reason should suggest where naming the link doesn't skip it.
    var exclusionUnderPrivate: SymlinkLoopError.Exclusion? {
        switch self {
        case .linkOnTheWayToDeeperLoop: .folder("T/Sub", holding: "T/Sub/loop")
        case .plain: .folder("Sources", holding: "Sources/loop")

        case .linkOnTheWay, .linkToIncludedFolder, .linkAboveIncludedFolder, .linkAboveDeeperIncludedFolder,
             .twoLinks, .holderOfIncludedFolder, .topLevelLink:
            nil
        }
    }

    /// The files a lint should cover once the loop is gone and nothing is left out.
    var files: Set<String> {
        switch self {
        case .linkToIncludedFolder, .linkAboveIncludedFolder: ["A.swift"]
        case .linkAboveDeeperIncludedFolder: ["S.swift"]

        case .linkOnTheWay, .linkOnTheWayToDeeperLoop, .twoLinks, .holderOfIncludedFolder, .topLevelLink, .plain:
            ["A.swift", "B.swift", "S.swift"]
        }
    }

    func workspace(underPrivate: Bool) throws -> LoopWorkspace {
        let workspace = try LoopWorkspace(config: yaml(excluding: "Nope"), loop: nil, underPrivate: underPrivate)
        try FileManager.default.removeItem(at: workspace.root.appendingPathComponent("App/Feature"))
        try workspace.folder("T/Sub")
        for file in ["App/B.swift", "T/Sub/S.swift"] {
            try "class foo {}\n".write(
                to: workspace.root.appendingPathComponent(file), atomically: true, encoding: .utf8
            )
        }
        for link in links {
            try workspace.link(link.path, to: link.destination)
        }
        return workspace
    }

    func yaml(excluding entry: String) -> String {
        let includedList = included.isEmpty ? "" : "included:\n" + included.map { "  - \($0)\n" }.joined()
        return includedList + "excluded:\n  - \(entry)\n"
    }
}

/// What the refusal says: which link, and how to get the lint through (issue #118).
@Suite
struct SymlinkLoopReasonTests {

    @Test("Under /private, the reason names the link that loops, and only an exclusion that works",
          arguments: LoopSetup.allCases)
    func reasonUnderPrivate(_ setup: LoopSetup) throws {
        let workspace = try setup.workspace(underPrivate: true)
        defer { workspace.remove() }
        try #require(workspace.root.path.hasPrefix("/private/"), "the temporary directory isn't under /private")

        #expect(throws: SymlinkLoopError(links: setup.named, exclusion: setup.exclusionUnderPrivate)) {
            try workspace.check()
        }
    }

    @Test("Elsewhere, excluding the link that loops always works", arguments: LoopSetup.allCases)
    func reasonElsewhere(_ setup: LoopSetup) throws {
        let workspace = try setup.workspace(underPrivate: false)
        defer { workspace.remove() }

        #expect(throws: SymlinkLoopError(links: setup.named, exclusion: .link(setup.named[0]))) {
            try workspace.check()
        }
    }

    /// Lints with the linked SwiftLint, in a child process: advice that doesn't stop the loop
    /// would crash it, and advice like setup D's would lint the wrong files.
    @Test("Under /private, SwiftLint lints the right files once the reason is followed",
          arguments: LoopSetup.allCases)
    func followingReasonWorks(_ setup: LoopSetup) async {
        await #expect(processExitsWith: .success) { [setup] in
            // Excluding a folder, where the reason suggests one.
            if case .folder(let folder, _) = setup.exclusionUnderPrivate {
                let workspace = try setup.workspace(underPrivate: true)
                defer { workspace.remove() }
                try setup.yaml(excluding: folder).write(to: workspace.config, atomically: true, encoding: .utf8)
                let linted = try await Self.lintedFiles(in: workspace)
                let left = folder == "Sources" ? "A.swift" : "S.swift"
                guard linted == setup.files.subtracting([left]) else { exit(2) }
            }
            // Removing the link, or any one of them.
            for link in setup.named {
                let workspace = try setup.workspace(underPrivate: true)
                defer { workspace.remove() }
                try FileManager.default.removeItem(at: workspace.root.appendingPathComponent(link))
                guard try await Self.lintedFiles(in: workspace) == setup.files else { exit(3) }
            }
        }
    }

    @Test("A loop beside the workspace is named by its full path, and excluding its folder works")
    func reasonBesideWorkspace() throws {
        let beside = try LoopWorkspace(config: "", underPrivate: true)
        defer { beside.remove() }
        let workspace = try LoopWorkspace(config: "excluded:\n  - Nope\n", loop: nil, underPrivate: true)
        defer { workspace.remove() }
        try workspace.link("Shared", to: beside.root.path)

        let error = #expect(throws: SymlinkLoopError.self) {
            try workspace.check()
        }
        let link = try #require(error?.links.first)
        #expect(link.hasPrefix("/") && link.hasSuffix(beside.root.lastPathComponent + "/Sources/loop"))
        let folder = String(link.dropLast("/loop".count))
        #expect(error?.exclusion == .folder(folder, holding: link))

        // A workspace of its own: SwiftLint caches a config by its path.
        let followed = try LoopWorkspace(config: "excluded:\n  - \(folder)\n", loop: nil, underPrivate: true)
        defer { followed.remove() }
        try followed.link("Shared", to: beside.root.path)
        try followed.check()
    }

    @Test("A second loop elsewhere doesn't hide an exclusion that gets rid of the first")
    func suggestsExclusionBesideAnotherLoop() throws {
        let workspace = try LoopWorkspace(config: "excluded:\n  - Nope\n")
        defer { workspace.remove() }
        try workspace.link("App/loop", to: "..")

        let first = try #require(#expect(throws: SymlinkLoopError.self) { try workspace.check() })
        #expect(first.exclusion == .link(first.links[0]))

        // A workspace of its own: SwiftLint caches a config by its path.
        let followed = try LoopWorkspace(config: "excluded:\n  - \(first.links[0])\n")
        defer { followed.remove() }
        try followed.link("App/loop", to: "..")
        let second = try #require(#expect(throws: SymlinkLoopError.self) { try followed.check() })
        #expect(Set(first.links + second.links) == ["App/loop", "Sources/loop"])
    }

    // MARK: - Wording

    @Test("With no exclusion that works, the reason only says to remove the link")
    func wordingWithoutExclusion() {
        let reason = SymlinkLoopError.loop("T/loop", exclusion: nil).errorDescription ?? ""
        #expect(reason.contains("the symlink at T/loop back into a folder that holds it"))
        #expect(reason.hasSuffix("To lint this workspace, remove the link: excluding it isn't enough here."))
    }

    @Test("Links that only loop together are both named, and not said to lead into a folder holding them")
    func wordingForTwoLinks() {
        let reason = SymlinkLoopError(links: ["App/x", "T/y"], exclusion: nil).errorDescription ?? ""
        #expect(reason.contains("the symlinks at App/x and T/y from one to the next and back"))
        #expect(!reason.contains("a folder that holds"))
        #expect(reason.contains("remove one of the links"))

        let excludable = SymlinkLoopError(links: ["App/x", "T/y"], exclusion: .link("App/x")).errorDescription ?? ""
        #expect(excludable.contains("Add App/x to `excluded`"))
    }

    // MARK: - Helpers

    /// The names of the files SwiftLint reports `type_name` in: every file holds one violation.
    private static func lintedFiles(in workspace: LoopWorkspace) async throws -> Set<String> {
        let data = try await SwiftLintInProcessActor()
            .executeLintCommand(configPath: workspace.config, workspacePath: workspace.root)
        let violations = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
        return Set(violations.filter { $0["rule_id"] as? String == "type_name" }.compactMap {
            ($0["file"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent }
        })
    }
}
