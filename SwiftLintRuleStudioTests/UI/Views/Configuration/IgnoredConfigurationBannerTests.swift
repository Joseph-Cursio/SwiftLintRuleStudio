//
//  IgnoredConfigurationBannerTests.swift
//  SwiftLintRuleStudioTests
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing
import ViewInspector

@MainActor
struct IgnoredConfigurationBannerTests {
    private func texts(onEveryRun: Bool) throws -> [String] {
        let banner = IgnoredConfigurationBanner(problem: RootConfigurationProblem(
            dropsOnEveryRun: onEveryRun,
            explanation: "base.yml has settings for `todo` under more than one of its names."
        ))
        return try banner.inspect().findAll(ViewType.Text.self).map { try $0.string() }
    }

    @Test("the banner gives the reason, without its Markdown, and says that changes have no effect")
    func testEveryRun() throws {
        let texts = try texts(onEveryRun: true)
        #expect(texts.first == "SwiftLint ignores this .swiftlint.yml")
        let message = try #require(texts.last)
        #expect(message.hasPrefix("base.yml has settings for todo under more than one of its names. The swiftlint"))
        #expect(message.hasSuffix("have no effect until this is fixed."))
    }

    @Test("where SwiftLint uses the configuration on some runs, the banner says so")
    func testSomeRuns() throws {
        let texts = try texts(onEveryRun: false)
        #expect(texts.first == "SwiftLint ignores this .swiftlint.yml on some runs")
        let message = try #require(texts.last)
        #expect(message.contains(" On those runs the swiftlint command falls back"))
        #expect(message.hasSuffix("don't count on those runs."))
    }
}
