import Foundation
@testable import SwiftLintInProcessBackend
import Testing

/// A folder symlink back into a folder holding it. SwiftLint, collecting files with `excluded`
/// set, follows such a link round for ever until the stack overflows — `SIGBUS` — and in-process
/// that is the app. The lints that could reach SwiftLint's walk run in a child process (exit
/// tests), so a regression fails the test instead of taking the test runner down.
@Suite
struct SymlinkLoopTests {

    // MARK: - Through the lint

    @Test("Linting a looping link with `excluded` set fails with an error, not a crash")
    func lintRefusesLoop() async {
        await #expect(processExitsWith: .success) {
            let workspace = try LoopWorkspace(config: "excluded:\n  - Build\n")
            defer { workspace.remove() }
            do {
                _ = try await SwiftLintInProcessActor()
                    .executeLintCommand(configPath: workspace.config, workspacePath: workspace.root)
                exit(2)
            } catch let error as SymlinkLoopError {
                guard error.links == ["Sources/loop"] else { exit(3) }
            }
        }
    }

    @Test("A looping link that `excluded` names lints like any workspace")
    func lintsExcludedLoop() async {
        await #expect(processExitsWith: .success) {
            let workspace = try LoopWorkspace(config: "excluded:\n  - Sources/loop\n")
            defer { workspace.remove() }
            let data = try await SwiftLintInProcessActor()
                .executeLintCommand(configPath: workspace.config, workspacePath: workspace.root)
            let violations = try JSONSerialization.jsonObject(with: data) as? [[String: Any]]
            guard violations?.contains(where: { $0["rule_id"] as? String == "type_name" }) == true else { exit(3) }
        }
    }

    /// Under `/private`, SwiftLint spells `excluded` with that prefix and matches a link's path
    /// without it, so naming the link doesn't skip it: `swiftlint lint` crashes there too.
    @Test("Under /private, a looping link that `excluded` names still fails the lint, not the app")
    func lintRefusesExcludedLoopUnderPrivate() async {
        await #expect(processExitsWith: .success) {
            let workspace = try LoopWorkspace(config: "excluded:\n  - Sources/loop\n", underPrivate: true)
            defer { workspace.remove() }
            guard workspace.root.path.hasPrefix("/private/") else { exit(4) }
            do {
                _ = try await SwiftLintInProcessActor()
                    .executeLintCommand(configPath: workspace.config, workspacePath: workspace.root)
                exit(2)
            } catch let error as SymlinkLoopError {
                let exclusion = SymlinkLoopError.Exclusion.folder("Sources", holding: "Sources/loop")
                guard error == .loop("Sources/loop", exclusion: exclusion) else { exit(3) }
            }
        }
    }

    /// Without `excluded`, SwiftLint lists files with `subpaths(atPath:)`, which doesn't follow
    /// links, so the check leaves that case alone.
    @Test("Without `excluded`, SwiftLint doesn't follow the loop, and the lint succeeds")
    func lintsLoopWithoutExclusions() async {
        await #expect(processExitsWith: .success) {
            let workspace = try LoopWorkspace(config: "disabled_rules:\n  - todo\n")
            defer { workspace.remove() }
            _ = try await SwiftLintInProcessActor()
                .executeLintCommand(configPath: workspace.config, workspacePath: workspace.root)
        }
    }

    // MARK: - The check alone

    // These never let SwiftLint walk the files, so they run in-process.

    @Test("A loop deeper down, through a link to a folder above, is refused at that link")
    func refusesDeepLoop() throws {
        let workspace = try LoopWorkspace(config: "excluded:\n  - Build\n", loop: nil)
        defer { workspace.remove() }
        try workspace.link("App/Feature/up", to: "../../App")

        let expected = SymlinkLoopError.loop("App/Feature/up", exclusion: .link("App/Feature/up"))
        #expect(throws: expected) {
            try workspace.check()
        }
    }

    @Test("A loop inside an excluded folder isn't walked, so isn't refused")
    func allowsLoopInExcludedFolder() throws {
        let workspace = try LoopWorkspace(config: "excluded:\n  - Vendor\n", loop: nil)
        defer { workspace.remove() }
        try workspace.link("Vendor/Pod/loop", to: "..")

        try workspace.check()
    }

    @Test("Links that reach one folder two ways, or a folder beside, aren't loops")
    func allowsLinksWithoutLoops() throws {
        let workspace = try LoopWorkspace(config: "excluded:\n  - Build\n", loop: nil)
        defer { workspace.remove() }
        try workspace.folder("Shared/Models")
        try workspace.link("Sources/shared", to: "../Shared")
        try workspace.link("App/models", to: "../Shared/Models")

        try workspace.check()
    }

    @Test("With `included`, only the loops in what it names are walked")
    func checksOnlyIncludedFolders() throws {
        let outside = try LoopWorkspace(config: "included:\n  - App\nexcluded:\n  - Build\n")
        defer { outside.remove() }
        try outside.check()

        let inside = try LoopWorkspace(config: "included:\n  - Sources\nexcluded:\n  - Build\n")
        defer { inside.remove() }
        #expect(throws: SymlinkLoopError.loop("Sources/loop", exclusion: .link("Sources/loop"))) {
            try inside.check()
        }
    }

    /// It is walked ignoring `excluded`, so no exclusion gets the lint through.
    @Test("A glob in `included` is checked from the folder above its first wildcard")
    func checksFromAboveGlob() throws {
        let workspace = try LoopWorkspace(config: "included:\n  - Sour*\nexcluded:\n  - Build\n")
        defer { workspace.remove() }

        #expect(throws: SymlinkLoopError.loop("Sources/loop", exclusion: nil)) {
            try workspace.check()
        }
    }

    @Test("Under /private, the refusal says to exclude the folder that holds the link, not the link")
    func advisesExcludingHolderUnderPrivate() throws {
        let workspace = try LoopWorkspace(config: "excluded:\n  - Sources/loop\n", underPrivate: true)
        defer { workspace.remove() }
        try #require(workspace.root.path.hasPrefix("/private/"), "the temporary directory isn't under /private")

        let error = #expect(throws: SymlinkLoopError.self) {
            try workspace.check()
        }
        #expect(error == .loop("Sources/loop", exclusion: .folder("Sources", holding: "Sources/loop")))
        let advice = try #require(error?.errorDescription)
        #expect(advice.contains("exclude Sources, the folder that holds it"))
        #expect(!advice.contains("Add it to `excluded`"))
    }

    @Test("Under /private, excluding the folder that holds a looping link keeps SwiftLint out of it")
    func allowsLoopInExcludedFolderUnderPrivate() throws {
        let workspace = try LoopWorkspace(config: "excluded:\n  - Sources\n", underPrivate: true)
        defer { workspace.remove() }
        try #require(workspace.root.path.hasPrefix("/private/"), "the temporary directory isn't under /private")

        try workspace.check()
    }
}
