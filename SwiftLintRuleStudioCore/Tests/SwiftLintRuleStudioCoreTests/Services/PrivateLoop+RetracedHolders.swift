//
//  PrivateLoop+RetracedHolders.swift
//  SwiftLintRuleStudioCoreTests
//
//  Loops SwiftLint gets out of through a folder that holds the workspace: the mirror holds that
//  folder when SwiftLint lints something more for going there, and only then.
//

nonisolated extension PrivateLoop {
    static let intoHolders: [Case] = lintedInHolders + nothingMoreInHolders

    /// It goes on to the folder holding the workspace, and lints what else is there.
    private static let lintedInHolders: [Case] = [
        Case(
            testDescription: "excluded workspace in a folder a link in it leads to",
            config: "included:\n  - Sources\nexcluded:\n  - ../ws\n  - ../kit\n",
            files: ["Other/O.swift"],
            links: [link("ws/Sources/up", to: "../..")],
            outcome: .lints(["Other/O.swift"])
        ),
        Case(
            testDescription: "links to two folders holding the workspace, one in the other",
            workspace: "top/mid/ws",
            config: "included:\n  - Sources\nexcluded:\n  - Sources\n",
            files: ["top/T.swift", "top/mid/M.swift", "top/mid/ws/Other/O.swift"],
            links: [
                link("top/mid/ws/Sources/up", to: "../.."),
                link("top/mid/ws/Sources/zfurther", to: "../../.."),
            ],
            outcome: .lints(["top/T.swift", "top/mid/M.swift", "top/mid/ws/Other/O.swift"])
        ),
        Case(
            testDescription: "link to a folder holding the workspace and a config it pulls in",
            workspace: "top/ws",
            config: "included:\n  - Sources\nchild_config: ../base.yml\nexcluded:\n  - Sources\n",
            files: ["top/T.swift", "top/Side/S.swift", "top/ws/Other/O.swift"],
            configs: ["top/base.yml": "excluded:\n  - Side\n"],
            links: [link("top/ws/Sources/up", to: "../..")],
            outcome: .lints(["top/T.swift", "top/ws/Other/O.swift"])
        ),
    ]

    /// Holding the folder all the same would stop the simulation, for what SwiftLint never gets to.
    private static let nothingMoreInHolders: [Case] = [
        Case(
            testDescription: "link to a folder with a config above it the mirror has no place for",
            workspace: "top/mid/ws",
            config: "included:\n  - Sources\n  - App/K/Deep\nexcluded:\n  - App\n",
            files: ["top/mid/ws/App/N.swift", "kit/Deep/D.swift"],
            configs: ["top/.swiftlint.yml": "line_length: 100\n"],
            links: [link("top/mid/ws/App/K", to: "../../../../kit"), link("kit/Deep/up", to: "../../top/mid")],
            underPrivate: false,
            outcome: .lints(["kit/Deep/D.swift", "top/mid/ws/Sources/A.swift"])
        ),
        Case(
            testDescription: "link to a folder with an excluded one whose config can't be read",
            workspace: "top/ws",
            config: "included:\n  - Sources\n  - ../../kit\nexcluded:\n  - ../ws\n  - ../Big\n",
            files: ["top/Big/N.swift"],
            configs: ["top/Big/.swiftlint.yml": "a: [\n"],
            links: [link("top/ws/Sources/up", to: "../..")],
            outcome: .lints(["kit/B.swift"])
        ),
        // The folder it leads to doesn't hold the workspace: that one the mirror needs.
        Case(
            testDescription: "loop on the way to an `included` folder outside the workspace",
            workspace: "top/ws",
            config: "included:\n  - Lnk/up/Other\n  - Sources\nexcluded:\n  - ../../kit/Deep\n",
            files: ["kit/Other/O.swift", "kit/Deep/D.swift"],
            links: [link("top/ws/Lnk", to: "../../kit/Deep"), link("kit/Deep/up", to: "..")],
            outcome: .lints(["kit/Other/O.swift", "top/ws/Sources/A.swift"])
        ),
    ]
}
