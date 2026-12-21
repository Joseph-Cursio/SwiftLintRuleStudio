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
}
