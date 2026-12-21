//
//  LinkedConfigPathTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Where a `parent_config` or `child_config` points, as SwiftLint finds it.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct LinkedConfigPathTests {
    /// Each as SwiftLint 0.65.1 finds it, run in `/ws`.
    @Test("A linked config's path is read as SwiftLint reads it", arguments: [
        ("base.yml", "/ws/Sub/base.yml"),
        ("../${DIR}/${PART}se.yml", "/ws/Shared/base.yml"),
        ("${ROOT}/base.yml", "/elsewhere/base.yml"),
        ("${PWD}/base.yml", "/ws/base.yml"),
        ("${PWD}/${DIR}/base.yml", "/ws/Shared/base.yml"),
        ("${NOPE}/base.yml", "/ws/Sub/${NOPE}/base.yml"),
        ("$ROOT/base.yml", "/ws/Sub/$ROOT/base.yml"),
    ])
    func linkedPath(written: String, expected: String) {
        let file = LinkedConfigPath.file(
            written,
            in: URL(fileURLWithPath: "/ws/Sub", isDirectory: true),
            workspaceRoot: URL(fileURLWithPath: "/ws", isDirectory: true),
            environment: ["DIR": "Shared", "PART": "ba", "ROOT": "/elsewhere", "PWD": "/not/the/workspace"]
        )
        #expect(file.path == expected)
    }

    @Test("A path starting with ~/ is in the home folder")
    func homeFolder() {
        let workspace = URL(fileURLWithPath: "/ws", isDirectory: true)
        let file = LinkedConfigPath.file("~/base.yml", in: workspace, workspaceRoot: workspace, environment: [:])
        #expect(file.path == FileManager.default.homeDirectoryForCurrentUser.path + "/base.yml")
    }
}
