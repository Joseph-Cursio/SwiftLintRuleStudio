//
//  PrivateLoop+RetracedConfigs.swift
//  SwiftLintRuleStudioCoreTests
//
//  Loops only SwiftLint's own walk settles, where what it walks takes reading: configs that pull in
//  others, patterns in `included`, and what can't be read as SwiftLint does.
//

nonisolated extension PrivateLoop {
    static let retracedConfigs: [Case] = pulledIn + includedPatterns + unsure

    /// SwiftLint merges the configs before it walks: a config's `included` takes the same path out
    /// of the `excluded` above it.
    private static let pulledIn: [Case] = [
        Case(
            testDescription: "folder a parent config excludes in another case",
            config: "parent_config: base.yml\n",
            files: ["ws/Vendor/V.swift"],
            configs: ["ws/base.yml": "excluded:\n  - vendor\n"],
            links: [link("ws/Vendor/loop", to: "..")],
            outcome: .lints(["ws/Sources/A.swift"])
        ),
        Case(
            testDescription: "folder a child config excludes in another case",
            config: "child_config: extra.yml\n",
            files: ["ws/Vendor/V.swift"],
            configs: ["ws/extra.yml": "excluded:\n  - vendor\n"],
            links: [link("ws/Vendor/loop", to: "..")],
            underPrivate: false,
            outcome: .lints(["ws/Sources/A.swift"])
        ),
        Case(
            testDescription: "parent config that only holds a comment",
            config: "parent_config: base.yml\nexcluded:\n  - vendor\n",
            configs: ["ws/base.yml": "# Nothing yet\n"],
            links: [link("ws/Vendor/loop", to: "..")],
            outcome: .lints(["ws/Sources/A.swift"])
        ),
        // Crashes, both.
        Case(
            testDescription: "folder a parent config excludes and the root one includes",
            config: "parent_config: base.yml\nincluded:\n  - Sources\n  - Vendor\nexcluded:\n  - Nope\n",
            configs: ["ws/base.yml": "excluded:\n  - Vendor\n"],
            links: [link("ws/Vendor/loop", to: "..")],
            underPrivate: false,
            outcome: .refused(saying: nil)
        ),
        Case(
            testDescription: "folder the root config excludes and a child one includes",
            config: "child_config: extra.yml\nexcluded:\n  - Vendor\n  - Nope\n",
            configs: ["ws/extra.yml": "included:\n  - Vendor\n"],
            links: [link("ws/Vendor/loop", to: "..")],
            underPrivate: false,
            outcome: .refused(saying: nil)
        ),
    ]

    private static let includedPatterns: [Case] = [
        Case(
            testDescription: "loop kept out below a folder an `included` pattern names",
            config: "included:\n  - Vend*\nexcluded:\n  - vendor/gen\n",
            files: ["ws/Vendor/V.swift", "ws/Vendor/Gen/G.swift"],
            links: [link("ws/Vendor/Gen/loop", to: "..")],
            outcome: .lints(["ws/Vendor/V.swift"])
        ),
        Case(
            testDescription: "loop kept out below a folder `**` in `included` finds",
            config: "included:\n  - \"**/Gen\"\nexcluded:\n  - app/gen/sub\n",
            files: ["ws/App/Gen/G.swift", "ws/App/Gen/Sub/S.swift"],
            links: [link("ws/App/Gen/Sub/loop", to: "..")],
            outcome: .lints(["ws/App/Gen/G.swift"])
        ),
        Case(
            testDescription: "loop kept out beside a name in `included` YAML takes for a number, and SwiftLint doesn't",
            config: "included:\n  - 0x10\n  - Sources\n  - Vendor\nexcluded:\n  - vendor/gen\n",
            files: ["ws/Vendor/V.swift", "ws/Vendor/Gen/G.swift"],
            links: [link("ws/Vendor/Gen/loop", to: "..")],
            outcome: .lints(["ws/Sources/A.swift", "ws/Vendor/V.swift"])
        ),
        // Crashes, all.
        Case(
            testDescription: "loop in a folder an `included` pattern names",
            config: "included:\n  - Vend*\nexcluded:\n  - Nope\n",
            links: [link("ws/Vendor/loop", to: ".")],
            outcome: .refused(saying: nil)
        ),
        Case(
            testDescription: "loop in a folder `**` in `included` finds",
            config: "included:\n  - \"**/Gen\"\nexcluded:\n  - Nope\n",
            links: [link("ws/App/Gen/loop", to: ".")],
            outcome: .refused(saying: nil)
        ),
        Case(
            testDescription: "loop in a folder an `included` pattern with braces names",
            config: "included:\n  - \"{Lib,Sources}*\"\nexcluded:\n  - Nope\n",
            links: [link("ws/Lib/loop", to: "..")],
            outcome: .refused(saying: nil)
        ),
        Case(
            testDescription: "loop in a folder `**` in `included` finds right in the workspace",
            config: "included:\n  - \"**/Gen\"\nexcluded:\n  - Nope\n",
            links: [link("ws/Gen/loop", to: "..")],
            outcome: .refused(saying: nil)
        ),
        Case(
            testDescription: "loop in an `included` folder named like a file",
            config: "included:\n  - Gen.swift\nexcluded:\n  - Nope\n",
            links: [link("ws/Gen.swift/loop", to: "..")],
            outcome: .refused(saying: "follows the symlink at Gen.swift/loop back into a folder that holds it")
        ),
        Case(
            testDescription: "loop in a folder an `included` pattern with a stray bracket names",
            config: "included:\n  - \"[Q*\"\nexcluded:\n  - Nope\n",
            links: [link("ws/[Q]/loop", to: "..")],
            outcome: .refused(saying: "follows the symlink at [Q]/loop back into a folder that holds it")
        ),
    ]

    /// SwiftLint lints these, but what it lints can't be told: refused, saying so.
    private static let unsure: [Case] = [
        Case(
            testDescription: "config pulled in by an environment variable that isn't set",
            config: "excluded:\n  - vendor\nchild_config: ${BUILD_DIR}/extra.yml\n",
            links: [link("ws/Vendor/loop", to: "..")],
            outcome: .refused(saying: "holds an environment variable that isn't set")
        ),
        Case(
            testDescription: "environment variable in `excluded`",
            config: "excluded:\n  - vendor\n  - ${BUILD_DIR}\n",
            links: [link("ws/Vendor/loop", to: "..")],
            outcome: .refused(saying: "holds an environment variable that isn't set")
        ),
        Case(
            testDescription: "parent config that isn't YAML",
            config: "parent_config: base.yml\nexcluded:\n  - vendor\n",
            configs: ["ws/base.yml": "a: [\n"],
            links: [link("ws/Vendor/loop", to: "..")],
            outcome: .refused(saying: "isn't valid YAML")
        ),
        Case(
            testDescription: "number in `included`",
            config: "included:\n  - 2024\n  - Sources\nexcluded:\n  - vendor\n",
            links: [link("ws/Vendor/loop", to: "..")],
            outcome: .refused(saying: "something other than text")
        ),
        // 0.65.1 reads the path two characters short and lints G.swift; a later one doesn't.
        Case(
            testDescription: "excluded file only some versions of SwiftLint skip",
            config: "excluded:\n  - vendor\n  - Dév/G.swift\n",
            files: ["ws/Dév/G.swift"],
            links: [link("ws/Vendor/loop", to: "..")],
            outcome: .refused(saying: "can depend on its version")
        ),
    ]
}
