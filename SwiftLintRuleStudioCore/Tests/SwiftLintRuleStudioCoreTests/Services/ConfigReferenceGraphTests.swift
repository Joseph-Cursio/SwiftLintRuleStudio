//
//  ConfigReferenceGraphTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Which ways of naming each other SwiftLint takes from the root config and those it pulls in.
//

@testable import SwiftLintRuleStudioCore
import Testing

struct ConfigReferenceGraphTests {
    private enum Reference {
        /// The first names the second in `parent_config`.
        case parent(String, String)
        /// The first names the second in `child_config`.
        case child(String, String)
    }

    /// The workspace's own config.
    private let own = "/w/ws/.swiftlint.yml"

    private func rejection(_ references: [Reference], isUnderPrivate: Bool = false) -> RootConfigurationRejection? {
        var graph = ConfigReferenceGraph(root: own, workspace: "/w/ws", isUnderPrivate: isUnderPrivate)
        for reference in references {
            switch reference {
            case let .parent(config, parent): graph.add(parent: parent, child: config, namedBy: config)
            case let .child(config, child): graph.add(parent: config, child: child, namedBy: config)
            }
        }
        return graph.rejection
    }

    @Test("a line of configs is taken, however long, and so is a config by itself")
    func line() {
        #expect(rejection([]) == nil)
        #expect(
            rejection([.child(own, "/w/last.yml"), .parent(own, "/w/base.yml"), .parent("/w/base.yml", "/w/top.yml")])
                == nil
        )
    }

    @Test("a cycle is rejected: a config that names itself, or a way back through others")
    func cycles() {
        #expect(rejection([.child(own, own)]) == .cycle([own]))
        #expect(rejection([.parent(own, "/w/a.yml"), .parent("/w/a.yml", own)]) == .cycle([own, "/w/a.yml"]))
        #expect(
            rejection([.child(own, "/w/a.yml"), .child("/w/a.yml", "/w/b.yml"), .child("/w/b.yml", own)])
                == .cycle([own, "/w/a.yml", "/w/b.yml"])
        )
    }

    @Test("a second parent or child is rejected, whichever config names it")
    func branches() {
        #expect(
            rejection([.parent(own, "/w/base.yml"), .child("/w/base.yml", "/w/other.yml")])
                == .severalChildren("/w/base.yml", children: [own, "/w/other.yml"])
        )
        #expect(
            rejection([.child(own, "/w/last.yml"), .parent("/w/last.yml", "/w/other.yml")])
                == .severalParents("/w/last.yml", parents: [own, "/w/other.yml"])
        )
    }

    /// SwiftLint 0.65.1 takes the others on every run, and those rejected here on some runs only.
    @Test("two configs may name each other, unless the first was named from outside the working directory")
    func namingEachOther() {
        let ownAndBase: [Reference] = [.parent(own, "/w/one/base.yml"), .child("/w/one/base.yml", own)]
        let besideOwn: [Reference] = [
            .parent(own, "/w/one/base.yml"),
            .parent("/w/one/base.yml", "/w/two/top.yml"),
            .child("/w/two/top.yml", "/w/one/base.yml"),
        ]
        let further: [Reference] = [
            .parent(own, "/w/one/base.yml"),
            .parent("/w/one/base.yml", "/w/two/top.yml"),
            .parent("/w/two/top.yml", "/w/first.yml"),
            .child("/w/first.yml", "/w/two/top.yml"),
        ]

        #expect(rejection(ownAndBase) == nil)
        #expect(rejection(besideOwn) == nil)
        #expect(rejection(further) == .namedBothWays(["/w/first.yml", "/w/two/top.yml"]))
        #expect(rejection(ownAndBase, isUnderPrivate: true) == nil)
        #expect(
            rejection(besideOwn, isUnderPrivate: true) == .namedBothWays(["/w/two/top.yml", "/w/one/base.yml"])
        )
    }

    @Test("the explanation names each config as the workspace's own would")
    func explanations() {
        func explain(_ reason: RootConfigurationRejection) -> String { reason.explanation(from: "/w/ws") }

        #expect(explain(.cycle([own])).hasPrefix(".swiftlint.yml pulls in itself"))
        #expect(
            explain(.cycle([own, "/w/a.yml", "/w/b.yml"]))
                == ".swiftlint.yml, ../a.yml and ../b.yml pull each other in, in a circle, with `parent_config` "
                + "or `child_config`."
        )
        #expect(
            explain(.severalChildren("/w/base.yml", children: [own, "/w/ws/other.yml"]))
                .hasPrefix("../base.yml has more than one child, .swiftlint.yml and other.yml,")
        )
    }

    @Test("a refusal says whether SwiftLint drops the configuration on every run or on some")
    func refusals() {
        func describe(_ reason: RootConfigurationRejection) -> String? {
            RejectedConfigurationError(rejection: reason, workspaceRoot: "/w/ws").errorDescription
        }

        #expect(
            describe(.cycle([own]))
                == "SwiftLint rejects this workspace's configuration and falls back to its defaults, so turning a "
                + "rule on may change nothing. .swiftlint.yml pulls in itself with `parent_config` or "
                + "`child_config`. Fix that to simulate."
        )
        #expect(
            describe(.namedBothWays(["/w/a.yml", "/w/b.yml"]))
                == "SwiftLint drops this workspace's configuration for its defaults on some runs, so turning a rule "
                + "on may change nothing. ../a.yml and ../b.yml name each other, as parent and child, which "
                + "SwiftLint takes for two references on some runs. Remove one of the two references to simulate."
        )
    }
}
