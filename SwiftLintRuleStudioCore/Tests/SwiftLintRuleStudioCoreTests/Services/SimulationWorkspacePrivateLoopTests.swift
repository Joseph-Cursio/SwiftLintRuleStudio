//
//  SimulationWorkspacePrivateLoopTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Under /private SwiftLint skips no symlink `excluded` names, but an excluded folder on the
//  way to one still keeps it out. These pin when a loop under /private fails the simulation,
//  and what its reason says to do, against what `swiftlint lint` does in /tmp — and which
//  links the mirror keeps, there and elsewhere, against what it lints.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct SimulationWorkspacePrivateLoopTests {

    // MARK: - Helpers

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    private func link(_ url: URL, to destination: String) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: url.path, withDestinationPath: destination)
    }

    /// A temp folder holding a workspace and, beside it, a folder outside it.
    private struct Layout {
        /// Clean this up.
        let base: URL
        /// Holds `.swiftlint.yml` and `Sources/A.swift`.
        let workspace: URL
    }

    /// A workspace at `<base>/<workspace>` with `config`, and `<base>/kit` beside it holding `B.swift`.
    private func makeLayout(
        config: String,
        workspace: String = "ws",
        base: URL = PrivateLoop.makeBase(underPrivate: true)
    ) throws -> Layout {
        let layout = Layout(base: base, workspace: base.appendingPathComponent(workspace, isDirectory: true))
        try write(config, to: layout.workspace.appendingPathComponent(".swiftlint.yml"))
        try write("let a = 1\n", to: layout.workspace.appendingPathComponent("Sources/A.swift"))
        try write("let b = 1\n", to: base.appendingPathComponent("kit/B.swift"))
        return layout
    }

    /// The mirror plan for `layout`'s workspace, which must be under /private or not as said.
    private func plan(_ layout: Layout, underPrivate: Bool) throws -> WorkspaceMirrorPlan {
        let scope = try MirrorScope.make(
            workspaceRoot: layout.workspace,
            rootConfig: layout.workspace.appendingPathComponent(".swiftlint.yml")
        )
        try #require(scope.isUnderPrivate == underPrivate, "\(layout.base.path)")
        return try WorkspaceMirrorPlan.make(for: scope)
    }

    // MARK: - Tests

    @Test("under /private SwiftLint follows an excluded loop all the same, so the simulation fails")
    func excludedCyclicLinkUnderPrivateFails() throws {
        // There it matches a link's path with /private dropped against patterns that keep it.
        let layout = try makeLayout(config: "excluded:\n  - Sources/loop\n")
        defer { try? FileManager.default.removeItem(at: layout.base) }
        try link(layout.workspace.appendingPathComponent("Sources/loop"), to: "..")

        let error = #expect(throws: MirrorUnsupportedSetupError.self) {
            try SimulationWorkspaceBuilder().makeWorkspace(for: Workspace(path: layout.workspace), baseConfigPath: nil)
        }
        // Excluding the folder that holds it does keep SwiftLint out; see the cases below.
        #expect(error?.reason.contains("exclude Sources, the folder that holds it, or remove the link") == true)
        #expect(error?.reason.contains("Add it to `excluded`") == false)
    }

    @Test(
        "under /private a loop an excluded folder on the way keeps SwiftLint out of is left out",
        arguments: PrivateLoop.keptOut
    )
    func keptOutLoop(_ loopCase: PrivateLoop.Case) throws {
        try check(loopCase)
    }

    @Test(
        "under /private a loop no exclusion keeps SwiftLint out of fails the simulation",
        arguments: PrivateLoop.notKeptOut
    )
    func notKeptOutLoop(_ loopCase: PrivateLoop.Case) throws {
        try check(loopCase)
    }

    @Test(
        "under /private a loop's reason names a folder to exclude only when that would work",
        arguments: PrivateLoop.advice
    )
    func loopAdvice(_ loopCase: PrivateLoop.Case) throws {
        try check(loopCase)
    }

    @Test(
        "under /private walk starts, every route and real paths decide a loop as SwiftLint does",
        arguments: PrivateLoop.routes
    )
    func loopRoutes(_ loopCase: PrivateLoop.Case) throws {
        try check(loopCase)
    }

    @Test(
        "the mirror reproduces what keeps SwiftLint out of a loop, and keeps the links it follows",
        arguments: PrivateLoop.mirror
    )
    func loopInMirror(_ loopCase: PrivateLoop.Case) throws {
        try check(loopCase)
    }

    @Test(
        "the mirror keeps the links SwiftLint goes through on the way to what `included` names",
        arguments: PrivateLoop.throughLinks
    )
    func linksOnTheWay(_ loopCase: PrivateLoop.Case) throws {
        try check(loopCase)
    }

    @Test(
        "outside /private an excluded folder or link on the way keeps SwiftLint out of a loop beyond",
        arguments: PrivateLoop.routeOutsidePrivate
    )
    func routeOutsidePrivate(_ loopCase: PrivateLoop.Case) throws {
        try check(loopCase)
    }

    @Test(
        "a loop only SwiftLint's own walk settles is simulated when that ends, and refused when it doesn't",
        arguments: PrivateLoop.retraced + PrivateLoop.retracedConfigs
    )
    func retracedLoop(_ loopCase: PrivateLoop.Case) throws {
        try check(loopCase)
    }

    @Test("a mirror SwiftLint would lint other files in than the workspace is refused")
    func mirrorReadDifferently() async throws {
        // SwiftLint reads Vendor's path two units short, as `…/Vend`, for the emoji above the
        // workspace and the one in it. In a mirror only the second counts: it reads `…/Vendo`,
        // which `excluded` names. That lib is Lib only its walk settles.
        let layout = try makeLayout(
            config: "excluded:\n  - lib\n  - G😀/Vendo\n",
            workspace: "w😀/ws",
            base: PrivateLoop.makeBase(underPrivate: false)
        )
        defer { try? FileManager.default.removeItem(at: layout.base) }
        try write("let x = 1\n", to: layout.workspace.appendingPathComponent("G😀/Vendor/V.swift"))
        try link(layout.workspace.appendingPathComponent("Lib/loop"), to: "..")

        try await expectRefusedMirror(of: layout.workspace, saying: "differently in a copy of it")
    }

    @Test("a mirror without the folder above the workspace a link goes on to is refused")
    func mirrorMissingFolderAbove() async throws {
        // In /tmp SwiftLint goes through the link once, and lints what is beside the workspace.
        let layout = try makeLayout(config: "included:\n  - Sources\nexcluded:\n  - ../ws\n  - ../kit\n")
        defer { try? FileManager.default.removeItem(at: layout.base) }
        try write("let x = 1\n", to: layout.base.appendingPathComponent("Other/O.swift"))
        try link(layout.workspace.appendingPathComponent("Sources/up"), to: "../..")

        try await expectRefusedMirror(of: layout.workspace, saying: "a folder that holds the workspace")
    }

    @Test("a mirror that holds the folder a link leads to, but not where `excluded` misses it, is refused")
    func mirrorOfHolderReadDifferently() async throws {
        // SwiftLint matches no pattern spelled with /private against a path; the mirror's is written
        // without, and would keep it out of Side.
        let base = PrivateLoop.makeBase(underPrivate: true)
        let layout = try makeLayout(
            config: "included:\n  - ../../kit\nexcluded:\n  - \"/private\(base.path)/top/S*\"\n",
            workspace: "top/ws",
            base: base
        )
        defer { try? FileManager.default.removeItem(at: layout.base) }
        try write("let x = 1\n", to: layout.base.appendingPathComponent("top/Side/S.swift"))
        try link(layout.base.appendingPathComponent("kit/up"), to: "../top")

        try await expectRefusedMirror(of: layout.workspace, saying: "differently in a copy of it")
    }

    /// Expects a mirror of `workspace` to be written and then refused: off the main actor, as Rule
    /// Audit makes it, and on it.
    private func expectRefusedMirror(of workspace: URL, saying reason: String) async throws {
        let builder = SimulationWorkspaceBuilder()
        let makeSynchronously: () throws -> SimulationWorkspace = {
            try builder.makeWorkspace(for: Workspace(path: workspace), baseConfigPath: nil)
        }
        let error = await #expect(throws: MirrorUnsupportedSetupError.self) {
            try await builder.makeWorkspace(for: Workspace(path: workspace), baseConfigPath: nil)
        }
        let synchronous = #expect(throws: MirrorUnsupportedSetupError.self) { try makeSynchronously() }
        #expect(error?.reason.contains(reason) == true, "\(error?.reason ?? "")")
        #expect(synchronous?.reason == error?.reason)
    }

    private func check(_ loopCase: PrivateLoop.Case) throws {
        let base = PrivateLoop.makeBase(underPrivate: loopCase.underPrivate)
        let config = loopCase.config.replacingOccurrences(of: "<base>", with: base.path)
        let layout = try makeLayout(config: config, workspace: loopCase.workspace, base: base)
        defer { try? FileManager.default.removeItem(at: layout.base) }
        for file in loopCase.files {
            try write("let x = 1\n", to: layout.base.appendingPathComponent(file))
        }
        for (path, text) in loopCase.configs {
            try write(text, to: layout.base.appendingPathComponent(path))
        }
        for link in loopCase.links {
            try self.link(layout.base.appendingPathComponent(link.path), to: link.destination)
        }

        switch loopCase.outcome {
        case .leftOut:
            let plan = try plan(layout, underPrivate: loopCase.underPrivate)
            #expect(!plan.links.contains { $0.path.hasSuffix("/loop") }, "\(plan.links.map(\.path))")

        case .refused(let advice):
            let error = #expect(throws: MirrorUnsupportedSetupError.self) {
                _ = try plan(layout, underPrivate: loopCase.underPrivate)
            }
            if let advice {
                #expect(error?.reason.contains(advice) == true, "\(error?.reason ?? "")")
                #expect(error?.reason.contains("Add it to `excluded`") == false)
            }

        case .keeps(let path):
            let plan = try plan(layout, underPrivate: loopCase.underPrivate)
            #expect(plan.links.contains { $0.path == path }, "\(plan.links.map(\.path))")
            // A link with nowhere to point dangles: SwiftLint finds nothing through it.
            #expect(!plan.links.map(\.destination).contains(""), "\(plan.links)")

        case .lints(let files):
            let plan = try plan(layout, underPrivate: loopCase.underPrivate)
            let expected = files.map { SwiftLintFileWalk.key(base.resolvingSymlinksInPath().path + "/" + $0) }
            #expect(plan.retracedFiles?.map(SwiftLintFileWalk.key).sorted() == expected.sorted())
            // Building the mirror checks that SwiftLint finds the same files in it.
            try SimulationWorkspaceBuilder()
                .makeWorkspace(for: Workspace(path: layout.workspace), baseConfigPath: nil)
                .cleanup()
        }
    }
}
