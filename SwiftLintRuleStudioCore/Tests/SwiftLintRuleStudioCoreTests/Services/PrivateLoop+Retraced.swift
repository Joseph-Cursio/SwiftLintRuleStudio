//
//  PrivateLoop+Retraced.swift
//  SwiftLintRuleStudioCoreTests
//
//  The layouts where the configs alone don't settle whether SwiftLint gets out of a loop, and its
//  own walk does.
//

nonisolated extension PrivateLoop {
    /// The four kinds of issue 176, each beside a neighbour SwiftLint does crash on.
    static let retraced: [Case] = accents + letterCase + secondPass + throughHolders + intoHolders

    /// SwiftLint reads a path holding an accent or an emoji short, and mostly skips what
    /// `excluded` names all the same: it matches the folder, or what is in it.
    private static let accents: [Case] = [
        Case(
            testDescription: "excluded folder under one with an accented name",
            workspace: "Développement/ws",
            config: "excluded:\n  - Vendor\n",
            files: ["Développement/ws/Vendor/Vendored.swift"],
            links: [link("Développement/ws/Vendor/loop", to: "..")],
            underPrivate: false,
            outcome: .lints(["Développement/ws/Sources/A.swift"])
        ),
        Case(
            testDescription: "excluded folder with an emoji in its name",
            config: "excluded:\n  - G😀\n",
            files: ["ws/G😀/G.swift"],
            links: [link("ws/G😀/loop", to: "..")],
            outcome: .lints(["ws/Sources/A.swift"])
        ),
        Case(
            testDescription: "excluded folder under one with an emoji in its name",
            workspace: "w😀/ws",
            config: "excluded:\n  - Vendor\n",
            links: [link("w😀/ws/Vendor/loop", to: "..")],
            underPrivate: false,
            outcome: .lints(["w😀/ws/Sources/A.swift"])
        ),
        // The path of the link itself, cut short, isn't the one `excluded` names. Crashes.
        Case(
            testDescription: "excluded link under a folder with an accented name",
            workspace: "Développement/ws",
            config: "excluded:\n  - Sources/loop\n",
            links: [link("Développement/ws/Sources/loop", to: "..")],
            underPrivate: false,
            outcome: .refused(saying: nil)
        ),
        // Cut short by more than `/Vendor/loop` is long. Crashes.
        Case(
            testDescription: "excluded folder under one with many accents in its name",
            workspace: "ééééééééééé/ws",
            config: "excluded:\n  - Vendor\n",
            links: [link("ééééééééééé/ws/Vendor/loop", to: "..")],
            underPrivate: false,
            outcome: .refused(saying: nil)
        ),
    ]

    private static let letterCase: [Case] = [
        Case(
            testDescription: "excluded folder in another case",
            config: "excluded:\n  - vendor\n",
            files: ["ws/Vendor/V.swift"],
            links: [link("ws/Vendor/loop", to: "..")],
            outcome: .lints(["ws/Sources/A.swift"])
        ),
        Case(
            testDescription: "excluded folder in another case, outside /private",
            config: "excluded:\n  - vendor\n",
            files: ["ws/Vendor/V.swift"],
            links: [link("ws/Vendor/loop", to: "..")],
            underPrivate: false,
            outcome: .lints(["ws/Sources/A.swift"])
        ),
        Case(
            testDescription: "excluded link in another case, outside /private",
            config: "excluded:\n  - Sources/LOOP\n",
            links: [link("ws/Sources/loop", to: "..")],
            underPrivate: false,
            outcome: .lints(["ws/Sources/A.swift"])
        ),
        // It is kept out of the first loop, and crashes on the second.
        Case(
            testDescription: "loop beside one in an excluded folder in another case",
            config: "excluded:\n  - zed\n",
            links: [link("ws/Zed/loop", to: ".."), link("ws/App/loop", to: "..")],
            outcome: .refused(saying: "follows the symlink at App/loop back")
        ),
        // Under /private it skips no link `excluded` names, in any case. Crashes.
        Case(
            testDescription: "excluded link in another case",
            config: "excluded:\n  - Sources/LOOP\n",
            links: [link("ws/Sources/loop", to: "..")],
            outcome: .refused(saying: nil)
        ),
    ]

    /// The link leads to the workspace, whose walk then skips the folder the first walk began in.
    /// The mirror must keep the link: SwiftLint lints the workspace's other files through it.
    private static let secondPass: [Case] = [
        Case(
            testDescription: "excluded folder an `included` walk starts from, beside another",
            config: "included:\n  - Sources\nexcluded:\n  - Sources\n",
            files: ["ws/Other/O.swift"],
            links: [link("ws/Sources/loop", to: "..")],
            outcome: .lints(["ws/Other/O.swift"])
        ),
        Case(
            testDescription: "excluded folder an `included` walk starts from, deeper",
            config: "included:\n  - App/Src\nexcluded:\n  - App/Src\n",
            files: ["ws/App/Src/S.swift", "ws/App/O.swift"],
            links: [link("ws/App/Src/loop", to: "..")],
            outcome: .lints(["ws/App/O.swift"])
        ),
        // The exclusion doesn't keep it from the folder the walk starts from, named like a file.
        Case(
            testDescription: "excluded folder named like a file an `included` walk starts from",
            config: "included:\n  - Foo.swift\nexcluded:\n  - Foo.swift\n",
            files: ["ws/Foo.swift/V.swift", "ws/Other/O.swift"],
            links: [link("ws/Foo.swift/loop", to: "..")],
            underPrivate: false,
            outcome: .lints(["ws/Foo.swift/V.swift", "ws/Other/O.swift", "ws/Sources/A.swift"])
        ),
        // The folder the link leads to is outside the workspace, and nothing else leads there.
        Case(
            testDescription: "excluded folder outside the workspace a link leads into",
            config: "excluded:\n  - ../kit/Deep\n",
            files: ["kit/Deep/D.swift"],
            links: [link("ws/Libs", to: "../kit/Deep"), link("kit/Deep/up", to: "..")],
            outcome: .lints(["kit/B.swift", "ws/Sources/A.swift"])
        ),
        Case(
            testDescription: "excluded folder outside the workspace an `included` walk starts from",
            config: "included:\n  - Sources\n  - ../kit/Deep\nexcluded:\n  - ../kit/Deep\n",
            files: ["kit/Deep/D.swift"],
            links: [link("kit/Deep/up", to: "..")],
            outcome: .lints(["kit/B.swift", "ws/Sources/A.swift"])
        ),
    ]

    private static let throughHolders: [Case] = [
        Case(
            testDescription: "`included` folder in the workspace, there twice through a link to a folder holding it",
            config: "included:\n  - ../kit/Up/ws/Sources\n  - Sources\nexcluded:\n  - Nope\n",
            links: [link("kit/Up", to: "..")],
            outcome: .lints(["ws/Sources/A.swift"])
        ),
        Case(
            testDescription: "`included` folder beside the workspace through a link to a folder holding it",
            config: "included:\n  - ../up/kit\nexcluded:\n  - Nope\n",
            links: [link("up", to: ".")],
            underPrivate: false,
            outcome: .lints(["kit/B.swift"])
        ),
        Case(
            testDescription: "`included` folder further out through a link to a folder holding the workspace",
            workspace: "top/ws",
            config: "included:\n  - ../up/shared\n  - Sources\nexcluded:\n  - Nope\n",
            files: ["shared/S.swift"],
            links: [link("top/up", to: "..")],
            outcome: .lints(["shared/S.swift", "top/ws/Sources/A.swift"])
        ),
        // It matches the folder by its real path, which `excluded` names from the workspace.
        Case(
            testDescription: "exclusion in an `included` folder through a link to a folder holding the workspace",
            config: "included:\n  - ../kit/Up/ws/Sources\nexcluded:\n  - Sources/Gen\n",
            files: ["ws/Sources/Gen/G.swift"],
            links: [link("kit/Up", to: "..")],
            underPrivate: false,
            outcome: .lints(["ws/Sources/A.swift"])
        ),
        // From the workspace itself the entry leads beside it just the same.
        Case(
            testDescription: "`included` folder beside the workspace through a link in it",
            config: "included:\n  - Lnk/kit\n  - Sources\nexcluded:\n  - Nope\n",
            files: ["kit/Sub/G.swift"],
            links: [link("ws/Lnk", to: "..")],
            outcome: .lints(["kit/B.swift", "kit/Sub/G.swift", "ws/Sources/A.swift"])
        ),
        Case(
            testDescription: "`included` folder in the workspace, out and back through a link in it",
            config: "included:\n  - Lnk/ws/Gen\n  - Sources\nexcluded:\n  - Nope\n",
            files: ["ws/Gen/G.swift"],
            links: [link("ws/Lnk", to: ".."), link("ws/Gen/M.swift", to: "G.swift")],
            underPrivate: false,
            outcome: .lints(["ws/Gen/G.swift", "ws/Sources/A.swift"])
        ),
        // It lints a file an entry names, or a pattern finds, by the path it is written with.
        Case(
            testDescription: "`included` file through a link to a folder holding the workspace",
            config: "included:\n  - ../up/kit/B.swift\nexcluded:\n  - Nope\n",
            links: [link("up", to: ".")],
            outcome: .lints(["up/kit/B.swift"])
        ),
        Case(
            testDescription: "`included` pattern through a link to a folder holding the workspace",
            config: "included:\n  - ../up/kit/*\nexcluded:\n  - Nope\n",
            links: [link("up", to: ".")],
            underPrivate: false,
            outcome: .lints(["up/kit/B.swift"])
        ),
        // With nothing excluded it walks the link itself, and all of what is beside the workspace.
        Case(
            testDescription: "`included` link to a folder holding the workspace",
            config: "included:\n  - Lnk\n",
            links: [link("ws/Lnk", to: "..")],
            outcome: .refused(saying: "a folder that holds the workspace")
        ),
        // With something excluded it walks nothing from it, whatever the variable stands for.
        Case(
            testDescription: "`included` link SwiftLint walks nothing from",
            config: "included:\n  - Sources\n  - Up\nexcluded:\n  - ${BUILD_DIR}/x\n",
            links: [link("ws/Up", to: "..")],
            outcome: .leftOut
        ),
        // Nothing keeps it out of the loop past the link. Crashes.
        Case(
            testDescription: "loop past a link to a folder holding the workspace",
            config: "included:\n  - ../kit/Up/ws/Sources\nexcluded:\n  - Nope\n",
            links: [link("kit/Up", to: ".."), link("ws/Sources/loop", to: "..")],
            outcome: .refused(saying: nil)
        ),
    ]
}
