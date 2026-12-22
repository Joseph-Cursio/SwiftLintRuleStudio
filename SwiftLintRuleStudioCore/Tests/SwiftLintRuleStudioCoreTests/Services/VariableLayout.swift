//
//  VariableLayout.swift
//  SwiftLintRuleStudioCoreTests
//
//  The layouts ``ImpactSimulatorVariablesEndToEndTests`` lints.
//

import Testing

/// A workspace where a path with a variable, or one written in an unusual way, decides what `line_length`
/// finds.
nonisolated struct VariableLayout: Sendable, CustomTestStringConvertible {
    let testDescription: String
    /// Each config, by its path from the workspace. `<base>` stands for the folder that holds the
    /// workspace, written from the home folder.
    let configs: [String: String]
    /// The files with a violation. Each of ``sources``, and `../Kit/K.swift`, has a line of 63 characters.
    let violations: [String]

    static let sources = ["Gen/G.swift", "Sources/A.swift"]

    static let all: [Self] = [
        Self(
            testDescription: "parent_config from ${PWD}",
            configs: [".swiftlint.yml": "parent_config: ${PWD}/base.yml\n", "base.yml": "line_length: 40\n"],
            violations: sources
        ),
        Self(
            testDescription: "child_config from ${PWD}",
            configs: [".swiftlint.yml": "child_config: ${PWD}/more.yml\n", "more.yml": "line_length: 40\n"],
            violations: sources
        ),
        Self(
            testDescription: "parent_config from ${PWD} in a config outside the workspace",
            configs: [
                ".swiftlint.yml": "parent_config: ${PWD}/../Shared/base.yml\n",
                "../Shared/base.yml": "parent_config: ${PWD}/base.yml\n",
                "base.yml": "line_length: 40\nexcluded:\n  - Gen\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "parent_config with a variable part way",
            configs: [
                ".swiftlint.yml": "parent_config: ../${USER}/${USER}.yml\n",
                "../${USER}/${USER}.yml": "line_length: 40\n",
            ],
            violations: sources
        ),
        Self(
            testDescription: "parent_config from ${PWD} that isn't there",
            configs: [".swiftlint.yml": "parent_config: ${PWD}/../.swiftlint.yml\nline_length: 40\n"],
            violations: sources
        ),
        Self(
            testDescription: "parent_config from ${HOME}, whose own excluded is from there too",
            configs: [
                ".swiftlint.yml": "parent_config: ${HOME}/<base>/Shared/base.yml\n",
                "../Shared/base.yml": "line_length: 40\nexcluded:\n  - ${HOME}/<base>/ws/Gen\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "parent_config and child_config from ~/",
            configs: [
                ".swiftlint.yml": "parent_config: ~/<base>/base.yml\nchild_config: ~/<base>/ws/more.yml\n",
                "../base.yml": "line_length: 40\n",
                "more.yml": "excluded:\n  - Gen\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "included from ${HOME}, beside the workspace and in it",
            configs: [
                ".swiftlint.yml": "line_length: 40\nincluded:\n  - ${HOME}/<base>/Kit\n  - ${HOME}/<base>/ws/Sources\n",
            ],
            violations: ["../Kit/K.swift", "Sources/A.swift"]
        ),
        Self(
            testDescription: "included from ${HOME}, beside something excluded",
            configs: [
                ".swiftlint.yml": "line_length: 40\nincluded:\n  - ${HOME}/<base>/ws\nexcluded:\n  - Gen\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        // SwiftLint compares the two as URLs, which tell `Gen/` from `Gen`.
        Self(
            testDescription: "included from ${HOME} with a trailing slash, which a parent's exclusion survives",
            configs: [
                ".swiftlint.yml": "parent_config: base.yml\nincluded:\n  - ${HOME}/<base>/ws/Gen/\n  - Sources\n",
                "base.yml": "line_length: 40\nexcluded:\n  - Gen\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "included from ${HOME} that is its config's own folder, which cancels an exclusion",
            configs: [
                ".swiftlint.yml": "child_config: ../Kit/k.yml\nincluded: [Sources]\nexcluded: [../Kit]\n",
                "../Kit/k.yml": "line_length: 40\nincluded:\n  - ${HOME}/<base>/Kit\n",
            ],
            violations: ["../Kit/K.swift", "Sources/A.swift"]
        ),
        Self(
            testDescription: "excluded from ${HOME} with a trailing slash, which an inclusion survives",
            configs: [
                ".swiftlint.yml": "parent_config: base.yml\nexcluded:\n  - ${HOME}/<base>/ws/Gen/\n",
                "base.yml": "line_length: 40\nincluded: [Gen, Sources]\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        // SwiftLint reads a config from its folder as another config spells it, and minds case when it
        // compares what the two include and exclude (#224).
        Self(
            testDescription: "parent_config from ${HOME} in another case, whose exclusion an inclusion cancels",
            configs: [
                ".swiftlint.yml": "parent_config: ${HOME}/<base>/WS/base.yml\nincluded: [Gen, Sources]\n",
                "base.yml": "line_length: 40\nexcluded:\n  - ${HOME}/<base>/ws/Gen\n",
            ],
            violations: sources
        ),
        Self(
            testDescription: "relative parent_config in another case, whose exclusion an inclusion cancels",
            configs: [
                ".swiftlint.yml": "parent_config: ../WS/base.yml\nincluded: [Gen, Sources]\n",
                "base.yml": "line_length: 40\nexcluded:\n  - ${HOME}/<base>/ws/Gen\n",
            ],
            violations: sources
        ),
        Self(
            testDescription: "parent_config in another case, whose exclusion in that case an inclusion doesn't cancel",
            configs: [
                ".swiftlint.yml": "parent_config: ../WS/base.yml\nincluded: [Gen, Sources]\n",
                "base.yml": "line_length: 40\nexcluded:\n  - ${HOME}/<base>/WS/Gen\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "a config that is both parent and child, in two cases, whose inclusion is one folder",
            configs: [
                ".swiftlint.yml": "parent_config: base.yml\nchild_config: ../WS/base.yml\n",
                "base.yml": "line_length: 40\nincluded:\n  - ${HOME}/<base>/ws/Sources\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        // The exclusion drops the inclusion, so the whole workspace is linted (#206).
        Self(
            testDescription: "child_config that excludes its own folder from ${HOME}, which the workspace includes",
            configs: [
                ".swiftlint.yml": "child_config: ../Kit/k.yml\nincluded: [../Kit]\nexcluded: [Nope]\n",
                "../Kit/k.yml": "line_length: 40\nexcluded:\n  - ${HOME}/<base>/Kit\n",
            ],
            violations: sources
        ),
        // To SwiftLint `Gen/.` is `Gen/`, and not `Gen` (#227).
        Self(
            testDescription: "included from ${PWD} with `/.` at its end, which a parent's exclusion survives",
            configs: [
                ".swiftlint.yml": "parent_config: base.yml\nincluded: [\"${PWD}/Gen/.\", Sources]\n",
                "base.yml": "line_length: 40\nexcluded: [Gen]\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "included above the workspace's parent with `/.` at its end, and excluded with `/`",
            configs: [
                ".swiftlint.yml": "parent_config: base.yml\nchild_config: k.yml\nincluded: [../../none/.]\n",
                "base.yml": "line_length: 40\n",
                "k.yml": "excluded: [../../none/]\n",
            ],
            violations: sources
        ),
        // The second `..` in `..//..` takes away the nothing between the slashes.
        Self(
            testDescription: "excluded through a doubled slash",
            configs: [".swiftlint.yml": "line_length: 40\nexcluded: [..//../ws/Gen]\n"],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "included through a doubled slash",
            configs: [".swiftlint.yml": "line_length: 40\nincluded: [..//../Kit, Sources]\n"],
            violations: ["../Kit/K.swift", "Sources/A.swift"]
        ),
        // It follows a link past a `..` in an absolute path, but not in a relative one.
        Self(
            testDescription: "included from ${HOME} by a link past a `..`",
            configs: [".swiftlint.yml": "line_length: 40\nincluded: [\"${HOME}/<base>/ws/../Lnk\"]\nexcluded: [Gen]\n"],
            violations: ["../Kit/K.swift"]
        ),
        Self(
            testDescription: "included from ${PWD} by a link past a `..`",
            configs: [".swiftlint.yml": "line_length: 40\nincluded: [\"${PWD}/../Lnk\"]\nexcluded: [Gen]\n"],
            violations: ["../Kit/K.swift"]
        ),
        Self(
            testDescription: "excluded from ${PWD} by a link past a `..`",
            configs: [
                ".swiftlint.yml": "line_length: 40\nincluded: [../Kit, Sources]\nexcluded: [\"${PWD}/../Lnk\"]\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "parent_config from ${PWD} by a link past a `..`",
            configs: [
                ".swiftlint.yml": "parent_config: ${PWD}/../Deep/Lnk/base.yml\n",
                "../Kit/base.yml": "line_length: 40\nincluded: [../ws/Sources]\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "included pattern from ${PWD}",
            configs: [".swiftlint.yml": "line_length: 40\nincluded:\n  - ${PWD}/*/A.swift\n"],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "excluded from ${HOME}",
            configs: [".swiftlint.yml": "line_length: 40\nexcluded:\n  - ${HOME}/<base>/ws/Gen\n"],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "included with a variable part way",
            configs: [".swiftlint.yml": "line_length: 40\nincluded:\n  - ../${USER}/../ws/Sources\n"],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "baseline from ${PWD}",
            configs: [".swiftlint.yml": "line_length: 40\nbaseline: ${PWD}/gen.json\n"],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "baseline from ${HOME}",
            configs: [".swiftlint.yml": "line_length: 40\nbaseline: ${HOME}/<base>/ws/gen.json\n"],
            violations: ["Sources/A.swift"]
        ),
    ]
}
