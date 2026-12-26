//
//  MutualReferencesAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  With the linked SwiftLint, the app warns about configs that name each other, and refuses to count with them, just
//  where that one leaves them out (#356).
//

import Foundation
import SwiftLintInProcessBackend
import SwiftLintRuleStudioCore
import Testing

@MainActor
@Suite(.serialized)
struct MutualReferencesAgreementTests {
    /// A chain whose last config turns `todo` off.
    enum Chain: CaseIterable {
        case local, remote
        /// SwiftLint always refuses this: the first of the two is named from another folder than the one it runs in.
        case remoteNamedElsewhere

        /// The text of each config, by its path from the workspace.
        var files: [String: String] {
            let address = "http://127.0.0.1:9/shared"
            // What an earlier run fetched.
            let copy = ".swiftlint/RemoteConfigCache/v1/http___127.0.0.1_9_shared"
            let off = "disabled_rules: [todo]\n"
            let remotePair = [
                "\(copy)-one.yml.yml": "parent_config: \(address)-two.yml\n",
                "\(copy)-two.yml.yml": "child_config: \(address)-one.yml\n" + off,
            ]
            switch self {
            case .local:
                return [
                    ".swiftlint.yml": "parent_config: shared/one.yml\n",
                    "shared/one.yml": "parent_config: two.yml\n",
                    "shared/two.yml": "parent_config: three.yml\n",
                    "shared/three.yml": "child_config: two.yml\n" + off,
                ]

            case .remote:
                return remotePair.merging([".swiftlint.yml": "parent_config: \(address)-one.yml\n"]) { $1 }

            case .remoteNamedElsewhere:
                return remotePair.merging([
                    ".swiftlint.yml": "parent_config: shared/base.yml\n",
                    "shared/base.yml": "parent_config: \(address)-one.yml\n",
                ]) { $1 }
            }
        }
    }

    enum Place: CaseIterable {
        case caches, underPrivate, throughSymlink, underPrivateThroughSymlink
        /// As a bookmark has it for a folder in `/tmp`.
        case writtenWithPrivate

        var isUnderPrivate: Bool { self != .caches && self != .throughSymlink }
        var isThroughSymlink: Bool { self == .throughSymlink || self == .underPrivateThroughSymlink }
    }

    private struct Report: Decodable {
        let rule_id: String // swiftlint:disable:this identifier_name
    }

    /// Runs `body` on a workspace with the configs of `chain`, and a comment `todo` finds.
    private func withWorkspace(
        _ chain: Chain,
        in place: Place,
        _ body: (URL) async throws -> Void
    ) async throws {
        let parent = place.isUnderPrivate ? FileManager.default.temporaryDirectory : URL.cachesDirectory
        let base = parent.appendingPathComponent("MutualReferences-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let files = chain.files.merging(["Sources/File.swift": "// TODO: it\nstruct Thing {}\n"]) { $1 }
        for (path, content) in files {
            let file = base.appendingPathComponent("Real/App/\(path)")
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try content.write(to: file, atomically: true, encoding: .utf8)
        }
        let link = base.appendingPathComponent("Link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: base.appendingPathComponent("Real"))
        let folder = base.appendingPathComponent(place.isThroughSymlink ? "Link/App" : "Real/App", isDirectory: true)
        try await body(
            place == .writtenWithPrivate ? URL(fileURLWithPath: "/private" + folder.path, isDirectory: true) : folder
        )
    }

    @Test(
        "the app warns where SwiftLint leaves the configs out, and only there",
        arguments: Chain.allCases, Place.allCases
    )
    func warnsWhereLeftOut(chain: Chain, place: Place) async throws {
        try await withWorkspace(chain, in: place) { workspace in
            let backend = SwiftLintInProcessActor()
            let output = try await backend.executeLintCommand(configPath: nil, workspacePath: workspace)
            let isLeftOut = try JSONDecoder().decode([Report].self, from: output).contains { $0.rule_id == "todo" }

            let suite = "MutualReferencesAgreementTests-\(UUID().uuidString)"
            defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
            let app = DependencyContainer(
                swiftLintCLI: backend,
                violationStorage: try ViolationStorageActor(useInMemory: true),
                userDefaults: try #require(UserDefaults(suiteName: suite))
            )
            try app.workspaceManager.openWorkspace(at: workspace)
            app.workspaceManager.checkConfigRuleLists()

            #expect((app.workspaceManager.ignoredConfigProblem != nil) == isLeftOut)
            // In these two, SwiftLint runs in a path with `/private` in front, which it leaves off the configs' paths.
            let isNamedElsewhere = chain == .remoteNamedElsewhere
                || (chain == .remote && [.underPrivateThroughSymlink, .writtenWithPrivate].contains(place))
            #expect(isLeftOut == isNamedElsewhere)
        }
    }

    @Test("Rule Audit counts with local ones", arguments: [Place.caches, .underPrivate])
    func auditCounts(place: Place) async throws {
        try await withWorkspace(.local, in: place) { workspace in
            let batch = try await ImpactSimulator(swiftLintCLI: SwiftLintInProcessActor()).simulateRules(
                ruleIds: ["explicit_top_level_acl"],
                workspace: Workspace(path: workspace),
                baseConfigPath: nil,
                classification: RuleClassification(optInRuleIds: ["explicit_top_level_acl"])
            )
            let result = try #require(batch.results.first)
            if case .failed(let reason) = result.measurement { Issue.record("\(reason ?? "")") }
            #expect(result.violationCount == 1)
        }
    }
}
