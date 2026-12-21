//
//  SwiftLintFileWalkTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  What SwiftLint's own walk, retraced, says of a workspace. What it finds is checked against
//  `swiftlint lint` in SimulationWorkspacePrivateLoopTests.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct SwiftLintFileWalkTests {
    /// What becomes of the walk of a workspace holding `files`, `Kit/loop`, a link to the workspace,
    /// and a link to the folder beside it, which holds three files.
    private func outcome(
        excluded: [String],
        included: [String] = [],
        files: [String] = ["Sources/A.swift"],
        isComplete: Bool = true,
        limit: Int = MirrorLinkDiscovery.outsideEntryLimit
    ) throws -> SwiftLintFileWalk.Outcome {
        let base = PrivateLoop.makeBase(underPrivate: false)
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = base.appending(path: "ws", directoryHint: .isDirectory)
        let paths = files.map { "ws/" + $0 } + ["ws/Kit/K.swift", "Beside/1.swift", "Beside/2.swift", "Beside/3.swift"]
        for path in paths {
            let file = base.appending(path: path)
            let folder = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try "let one = 1\n".write(to: file, atomically: true, encoding: .utf8)
        }
        for (path, destination) in ["ws/Kit/loop": "..", "ws/Out": "../Beside"] {
            let link = base.appending(path: path).path
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: destination)
        }
        let config = SwiftLintFileWalk.Config(file: nil, included: included, excluded: excluded)
        return try SwiftLintFileWalk(workspace: workspace, configs: [config], isComplete: isComplete)
            .run(outsideEntryLimit: limit)
    }

    private func doubt(_ outcome: SwiftLintFileWalk.Outcome) -> SwiftLintFileWalk.Doubt? {
        if case .undecided(let doubt) = outcome { doubt } else { nil }
    }

    @Test("a walk that ends gives its files and the links it goes through")
    func finds() throws {
        guard case .finds(let found) = try outcome(excluded: ["kit"]) else {
            Issue.record("The walk doesn't end")
            return
        }
        #expect(found.files.map { URL(filePath: $0).lastPathComponent }.sorted()
            == ["1.swift", "2.swift", "3.swift", "A.swift"])
        #expect(found.followedLinks.map { URL(filePath: $0).lastPathComponent } == ["Out"])
    }

    @Test("with nothing excluded it goes into no link but one an entry names")
    func nothingExcluded() throws {
        func names(_ included: [String]) throws -> [String] {
            guard case .finds(let found) = try outcome(excluded: [], included: included) else { return ["undecided"] }
            return found.files.map { URL(filePath: $0).lastPathComponent }.sorted()
        }
        #expect(try names([]) == ["A.swift", "K.swift"])
        #expect(try names(["Kit", "Kit/K.swift"]) == ["K.swift"])
        #expect(try names(["Out"]) == ["1.swift", "2.swift", "3.swift"])
        #expect(try doubt(outcome(excluded: [], included: ["Out"], limit: 2)) == .size)
    }

    @Test("a walk that never ends names the link it goes round through")
    func neverEnds() throws {
        guard case .neverEnds(let link) = try outcome(excluded: ["Nope"]) else {
            Issue.record("The walk ends")
            return
        }
        #expect(link?.hasSuffix("/ws/Kit/loop") == true, "\(link ?? "nil")")
    }

    @Test("files only some versions of SwiftLint skip leave it undecided")
    func versionsDiffer() throws {
        let files = ["Sources/A.swift", "Dév/G.swift"]
        #expect(try doubt(outcome(excluded: ["kit", "Dév/G.swift"], files: files)) == .matching)
        guard case .finds = try outcome(excluded: ["kit", "Dév"], files: files) else {
            Issue.record("The versions find the same files with the whole folder excluded")
            return
        }
    }

    @Test("a pattern SwiftLint may never finish matching leaves it undecided")
    func endlessMatch() throws {
        let files = ["Sources/A.swift", "\u{1F600}"]
        #expect(try doubt(outcome(excluded: ["kit", "*-/-"], files: files)) == .matching)
    }

    @Test("configs that can't be read as SwiftLint does leave it undecided")
    func unreadConfigs() throws {
        #expect(try doubt(outcome(excluded: ["kit"], isComplete: false)) == .configuration)
        #expect(try doubt(outcome(excluded: ["kit", "${BUILD_DIR}"])) == .configuration)
        #expect(try doubt(outcome(excluded: ["kit"], included: ["${SOURCES}"])) == .configuration)
        #expect(try doubt(outcome(excluded: ["${PWD}/kit"])) == nil)
    }

    @Test("an entry naming an environment variable cancels another config's that names the same")
    func variablesCancel() throws {
        let base = PrivateLoop.makeBase(underPrivate: false)
        defer { try? FileManager.default.removeItem(at: base) }
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let parent = SwiftLintFileWalk.Config(
            file: base.appending(path: "base.yml"), included: [], excluded: ["${GENERATED}", "${OTHER}"]
        )
        let root = SwiftLintFileWalk.Config(file: nil, included: ["Sources", "${GENERATED}"], excluded: [])

        let merged = SwiftLintFileWalk(workspace: base, configs: [parent, root], isComplete: true).mergedEntries()
        #expect(merged.excluded.map(\.index) == [1])
        #expect(merged.included.map(\.index) == [0, 1])
    }

    @Test("too much outside the workspace leaves it undecided")
    func tooMuchOutside() throws {
        #expect(try doubt(outcome(excluded: ["kit"], limit: 2)) == .size)
        #expect(try doubt(outcome(excluded: ["kit"], limit: 3)) == nil)
    }
}
