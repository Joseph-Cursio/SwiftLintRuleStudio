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
    private func texts(onEveryRun: Bool, rootAloneCause: RootConfigAloneCause? = nil) throws -> [String] {
        let banner = IgnoredConfigurationBanner(problem: RootConfigurationProblem(
            dropsOnEveryRun: onEveryRun,
            explanation: "base.yml has settings for `todo` under more than one of its names.",
            rootAloneCause: rootAloneCause
        ))
        return try banner.inspect().findAll(ViewType.Text.self).map { try $0.string() }
    }

    @Test("the banner gives the reason, without its Markdown, and says that changes have no effect")
    func testEveryRun() throws {
        let texts = try texts(onEveryRun: true)
        #expect(texts.first == "SwiftLint ignores this .swiftlint.yml")
        let message = try #require(texts.last)
        #expect(message.hasPrefix("base.yml has settings for todo under more than one of its names. SwiftLint uses no"))
        #expect(message.hasSuffix("have no effect until this is fixed."))
    }

    @Test("where SwiftLint uses the configuration on some runs, the banner says so")
    func testSomeRuns() throws {
        let texts = try texts(onEveryRun: false)
        #expect(texts.first == "SwiftLint ignores this .swiftlint.yml on some runs")
        let message = try #require(texts.last)
        #expect(message.contains(" On those runs SwiftLint uses no setting"))
        #expect(message.hasSuffix("don't count on those runs."))
    }

    @Test("where SwiftLint still applies the file by itself, the banner says that only what it pulls in is ignored")
    func testAppliedAlone() throws {
        for (onEveryRun, end) in [(true, ""), (false, " on some runs")] {
            let cause: RootConfigAloneCause = onEveryRun ? .underPrivate : .openedByAnotherPath
            let texts = try texts(onEveryRun: onEveryRun, rootAloneCause: cause)
            #expect(texts.first == "SwiftLint ignores parent_config and child_config in this .swiftlint.yml" + end)
            #expect(texts.last == "base.yml has settings for todo under more than one of its names. "
                + cause.explanation(onEveryRun: onEveryRun))
        }
    }
}
