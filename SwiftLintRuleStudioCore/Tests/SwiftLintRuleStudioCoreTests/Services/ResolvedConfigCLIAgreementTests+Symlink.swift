//
//  ResolvedConfigCLIAgreementTests+Symlink.swift
//  SwiftLintRuleStudioCoreTests
//
//  What SwiftLint reports in a workspace opened through a symlink.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

extension ResolvedConfigCLIAgreementTests {
    /// Outside `/private`: SwiftLint runs in the real folder, and gets the path with the symlink in it.
    @Test("and in a workspace opened through a symlink", arguments: refusedUnderPrivate)
    func agreesThroughSymlink(_ testCase: CLIAgreementCase) async throws {
        try await expectAgreement(on: testCase, in: .cachesDirectory, throughSymlink: true)
    }

    /// SwiftLint runs in the workspace's folder, whose path has no symlink in it then.
    @Test("a workspace opened through a symlink to a folder above it is read the same", arguments: refused + accepted)
    func readsTheSameThroughSymlink(_ testCase: CLIAgreementCase) throws {
        let (repository, workspace) = try makeWorkspace(testCase)
        let link = repository.deletingLastPathComponent().appendingPathComponent("Link-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: link)
            try? FileManager.default.removeItem(at: repository)
        }
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: repository)
        let linked = link.appendingPathComponent("App", isDirectory: true)

        let tree = ConfigTreeDiscovery().discover(in: workspace)
        // What SwiftLint does then is another matter, see above.
        let problem = ConfigTreeDiscovery().discover(in: linked).rootProblem
        #expect(problem?.explanation == tree.rootProblem?.explanation)
        #expect(problem?.dropsOnEveryRun == tree.rootProblem?.dropsOnEveryRun)
        let areUsed = try [workspace, linked].map { folder in
            let file = folder.appendingPathComponent(".swiftlint.yml")
            let config = try YAMLConfigurationEngine.parse(String(contentsOf: file, encoding: .utf8))
            return ConfigTreeDiscovery.linkedConfigs(of: config, at: file).areUsed
        }
        #expect(areUsed[0] == areUsed[1])
    }
}
