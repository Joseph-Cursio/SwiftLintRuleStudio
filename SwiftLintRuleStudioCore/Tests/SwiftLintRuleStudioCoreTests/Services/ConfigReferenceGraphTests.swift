//
//  ConfigReferenceGraphTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Which ways of naming each other SwiftLint takes from the root config and those it pulls in.
//

import SwiftLintCLISeam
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

    private func rejection(
        _ references: [Reference],
        hasPrivatePrefix: Bool = false,
        mutualReferences: MutualReferences = .usedOnSomeRuns
    ) -> RootConfigurationRejection? {
        var graph = ConfigReferenceGraph(
            root: own,
            workspace: "/w/ws",
            hasPrivatePrefix: hasPrivatePrefix,
            mutualReferences: mutualReferences
        )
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
        #expect(rejection(further) == .namedBothWays(["/w/first.yml", "/w/two/top.yml"], onEveryRun: false))
        #expect(rejection(ownAndBase, hasPrivatePrefix: true) == nil)
        #expect(
            rejection(besideOwn, hasPrivatePrefix: true)
                == .namedBothWays(["/w/two/top.yml", "/w/one/base.yml"], onEveryRun: false)
        )
        // The SwiftLint built into the app takes them all (#352).
        for references in [ownAndBase, besideOwn, further] {
            for hasPrivatePrefix in [false, true] {
                #expect(
                    rejection(references, hasPrivatePrefix: hasPrivatePrefix, mutualReferences: .usedOnEveryRun) == nil
                )
            }
        }
    }

    @Test("the SwiftLint built into the app refuses two remote configs only where another folder names the first")
    func remoteConfigsInTheApp() {
        let (one, two) = ("https://example.com/one.yml", "https://example.com/two.yml")
        func rejection(from folder: String, hasPrivatePrefix: Bool = false) -> RootConfigurationRejection? {
            var graph = ConfigReferenceGraph(
                root: own,
                workspace: "/w/ws",
                hasPrivatePrefix: hasPrivatePrefix,
                mutualReferences: .usedOnEveryRun
            )
            let base = folder == "/w/ws" ? own : folder + "/base.yml"
            if base != own { graph.add(parent: base, child: own, namedBy: own) }
            graph.add(parent: one, child: base, namedBy: base, in: folder, remote: .parent)
            graph.add(parent: two, child: one, namedBy: one, in: folder, remote: .parent)
            graph.add(parent: two, child: one, namedBy: two, in: folder, remote: .child)
            return graph.rejection
        }
        #expect(rejection(from: "/w/ws") == nil)
        #expect(rejection(from: "/w/up") == .namedBothWays([two, one], onEveryRun: true))
        #expect(rejection(from: "/w/ws", hasPrivatePrefix: true) == .namedBothWays([two, one], onEveryRun: true))
    }

    /// SwiftLint 0.65.1 takes the last one on every run, drops the first on some, and the others on every run.
    @Test("remote configs that lead back to each other are told apart by the folder that first names them")
    func remoteConfigs() {
        let (one, two) = ("https://example.com/one.yml", "https://example.com/two.yml")
        // `one` is pulled in from `folder`, and names `two`, which names `one`; or itself, if `two` is nil.
        func rejection(from folder: String, asParents: Bool, two: String?) -> RootConfigurationRejection? {
            var graph = ConfigReferenceGraph(root: own, workspace: "/w/ws", hasPrivatePrefix: false)
            let base = folder == "/w/ws" ? own : folder + "/base.yml"
            func add(_ source: String, _ named: String, asParent: Bool) {
                graph.add(
                    parent: asParent ? named : source,
                    child: asParent ? source : named,
                    namedBy: source,
                    in: folder,
                    remote: asParent ? .parent : .child
                )
            }
            if base != own {
                graph.add(parent: asParents ? base : own, child: asParents ? own : base, namedBy: own)
            }
            add(base, one, asParent: asParents)
            add(one, two ?? one, asParent: asParents)
            if let two { add(two, one, asParent: !asParents) }
            return graph.rejection
        }

        #expect(rejection(from: "/w/ws", asParents: true, two: two) == .namedBothWays([two, one], onEveryRun: false))
        #expect(rejection(from: "/w/up", asParents: true, two: two) == .namedBothWays([two, one], onEveryRun: true))
        #expect(rejection(from: "/w/ws", asParents: false, two: nil) != nil)
        #expect(rejection(from: "/w/up", asParents: true, two: nil) != nil)
        #expect(rejection(from: "/w/up", asParents: false, two: nil) == nil)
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
        #expect(
            RootConfigurationRejection.remoteNamesLocal("https://example.com/secret/a.yml", local: "b.yml")
                .explanation(
                    from: "/w/ws",
                    writtenAddresses: ["https://example.com/secret/a.yml": "https://example.com/${TOKEN}/a.yml"]
                )
                .hasPrefix("https://example.com/${TOKEN}/a.yml pulls in b.yml, a local file, with")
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
            describe(.namedBothWays(["/w/a.yml", "/w/b.yml"], onEveryRun: false))
                == "SwiftLint drops this workspace's configuration for its defaults on some runs, so turning a rule "
                + "on may change nothing. ../a.yml and ../b.yml name each other, as parent and child, which "
                + "SwiftLint takes for two references on some runs. Remove one of the two references to simulate."
        )
    }
}
