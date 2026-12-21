//
//  ConfigPathVariablesTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  What an environment variable in a config's path stands for, as SwiftLint fills it in.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct ConfigPathVariablesTests {
    private static let environment = ["DIR": "Shared", "ROOT": "/elsewhere", "PWD": "/not/the/workspace"]

    @Test("Variables are filled in anywhere, but for a ${PWD} the path starts with", arguments: [
        ("Sources", "Sources"),
        ("../${DIR}/${DIR}.yml", "../Shared/Shared.yml"),
        ("${ROOT}/base.yml", "/elsewhere/base.yml"),
        ("${PWD}", "${PWD}"),
        ("${PWD}/${DIR}/base.yml", "${PWD}/Shared/base.yml"),
        ("${PWD}/a${PWD}", "${PWD}/a/ws"),
        ("${PWD}Other", "/wsOther"),
        ("$DIR/${NOPE}/base.yml", "$DIR/${NOPE}/base.yml"),
    ])
    func filledIn(written: String, expected: String) {
        let workspace = URL(fileURLWithPath: "/ws", isDirectory: true)
        let filled = ConfigPathVariables.fill(written, workspaceRoot: workspace, environment: Self.environment)
        #expect(filled == expected)
    }

    @Test("In a copy of the workspace a path is written from the config's folder", arguments: [
        ("Sources", "Sources"),
        ("", "."),
        ("${PWD}/Sources", "../Sources"),
        ("${PWD}/Sub/", "."),
        ("/ws/Sub", "../Sub"),
        ("/ws/Sources/", "../Sources/"),
        ("/ws/Sources/*.swift", "../Sources/*.swift"),
        ("/private/tmp/x/../base.yml", "../../tmp/base.yml"),
    ])
    func fromFolder(path: String, expected: String) {
        #expect(MirrorPaths.fromFolder(path, base: "/ws/Sub", workspaceRoot: URL(fileURLWithPath: "/ws")) == expected)
    }

    @Test("Only a variable that isn't set remains", arguments: [
        ("${PWD}/base.yml", false), ("${NOPE}/base.yml", true), ("${PWD}/${NOPE}", true), ("base.yml", false),
    ])
    func remaining(path: String, isLeft: Bool) {
        #expect(ConfigPathVariables.remain(in: path) == isLeft)
    }
}
