//
//  BranchFilesCase.swift
//  SwiftLintRuleStudioTests
//
//  Repositories whose branches have their configs in different places
//

import Testing

/// A repository with the branches `main`, which is checked out, and `release`. Each file turns one rule off, which
/// tells whether it was read.
nonisolated struct BranchFilesCase: Sendable, CustomTestStringConvertible {
    /// The absolute path of the folder around the repository, in a link's.
    static let around = "{around}"
    static let own = "parent_config: team.yml\n"
    static let noTodo = "disabled_rules: [todo]\n"
    static let noCast = "disabled_rules: [force_cast]\n"

    let testDescription: String
    /// The text of each file by its path from the top of the repository, or `-> path` for a link.
    let main: [String: String]
    let release: [String: String]
    /// What is on disk and not in git. A path can lead to the folder around the repository.
    var untracked: [String: String] = [:]
    /// The folder opened, from the folder around the repository.
    var project = "repo"
    /// The rules that are off on one side only.
    let offHere: [String]
    let offOnRelease: [String]

    static let all: [Self] = [
        Self(
            testDescription: "a parent both have",
            main: [".swiftlint.yml": own, "team.yml": noTodo],
            release: [".swiftlint.yml": own, "team.yml": noCast],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a parent and its parent, which only the branch names",
            main: [".swiftlint.yml": noTodo],
            release: [
                ".swiftlint.yml": own,
                "team.yml": "parent_config: Config/base.yml\n",
                "Config/base.yml": noCast,
            ],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a parent the branch doesn't have",
            main: [".swiftlint.yml": own, "team.yml": noTodo],
            release: [".swiftlint.yml": own],
            offHere: ["todo"], offOnRelease: []
        ),
        Self(
            testDescription: "a parent git doesn't track, which a checkout leaves",
            main: [".swiftlint.yml": own],
            release: [".swiftlint.yml": own + noCast],
            untracked: ["repo/team.yml": noTodo],
            offHere: [], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a parent outside the repository",
            main: [".swiftlint.yml": "parent_config: ../outside.yml\n"],
            release: [".swiftlint.yml": "parent_config: ../outside.yml\n" + noCast],
            untracked: ["outside.yml": noTodo],
            offHere: [], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a child",
            main: [".swiftlint.yml": "child_config: team.yml\n", "team.yml": noTodo],
            release: [".swiftlint.yml": "child_config: team.yml\n", "team.yml": noCast],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a project in a folder, with a parent above it",
            main: [
                "App/.swiftlint.yml": "parent_config: ../team.yml\n",
                "team.yml": noTodo,
                ".swiftlint.yml": "disabled_rules: [line_length]\n",
            ],
            release: [
                "App/.swiftlint.yml": "parent_config: ../team.yml\n",
                "team.yml": noCast,
                ".swiftlint.yml": "disabled_rules: [colon]\n",
            ],
            project: "repo/App",
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a project opened through a link to its folder",
            main: ["App/.swiftlint.yml": own, "App/team.yml": noTodo],
            release: ["App/.swiftlint.yml": own, "App/team.yml": noCast],
            untracked: ["link": "-> repo/App"],
            project: "link",
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a project opened through a link to its folder, with a parent above it on the branch only",
            main: ["App/.swiftlint.yml": noTodo],
            release: ["App/.swiftlint.yml": "parent_config: ../team.yml\n", "team.yml": noCast],
            untracked: ["links/app": "-> ../repo/App"],
            project: "links/app",
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a folder with an accent and a space in its name",
            main: ["Données \u{E9}/.swiftlint.yml": noTodo],
            release: ["Données \u{E9}/.swiftlint.yml": noCast],
            project: "repo/Données \u{E9}",
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a config that is a link, on the branch",
            main: [".swiftlint.yml": noTodo],
            release: [".swiftlint.yml": "-> Config/lint.yml", "Config/lint.yml": noCast],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a parent in a folder that is a link, on both",
            main: [
                ".swiftlint.yml": "parent_config: Shared/team.yml\n",
                "Shared": "-> Config",
                "Config/team.yml": noTodo,
            ],
            release: [
                ".swiftlint.yml": "parent_config: Shared/team.yml\n",
                "Shared": "-> Rules",
                "Rules/team.yml": noCast,
            ],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a link out of the repository",
            main: [".swiftlint.yml": noTodo],
            release: [".swiftlint.yml": "-> ../outside.yml"],
            untracked: ["outside.yml": noCast],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a link, on both, to a file git doesn't track",
            main: [".swiftlint.yml": own, "team.yml": "-> Fetched/team.yml"],
            release: [".swiftlint.yml": own + noCast, "team.yml": "-> Fetched/team.yml"],
            untracked: ["repo/Fetched/team.yml": noTodo],
            offHere: [], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a config that is a link, on the branch, to a file git doesn't track",
            main: [".swiftlint.yml": noTodo],
            release: [".swiftlint.yml": "-> Fetched/lint.yml"],
            untracked: ["repo/Fetched/lint.yml": noCast],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a config that is a link on both, each to another file git doesn't track",
            main: ["App/.swiftlint.yml": "-> ../Fetched/one.yml", "Rules": "-> Fetched"],
            release: ["App/.swiftlint.yml": "-> ../Rules/./two.yml", "Rules": "-> Fetched"],
            untracked: ["repo/Fetched/one.yml": noTodo, "repo/Fetched/two.yml": noCast],
            project: "repo/App",
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a parent that is a link to a file the branch lacks and the other has",
            main: [".swiftlint.yml": own, "team.yml": "-> base.yml", "base.yml": noTodo],
            release: [".swiftlint.yml": own + noCast, "team.yml": "-> base.yml"],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a parent that is a link, on one side only, to a file git doesn't track",
            main: [".swiftlint.yml": own, "team.yml": "-> Fetched/team.yml"],
            release: [".swiftlint.yml": own],
            untracked: ["repo/Fetched/team.yml": noTodo],
            offHere: ["todo"], offOnRelease: []
        ),
        Self(
            testDescription: "a parent in a folder that is a link with an accent in its name, on both",
            main: [
                ".swiftlint.yml": "parent_config: Réglages/team.yml\n",
                "Réglages": "-> Données",
                "Données/team.yml": noTodo,
            ],
            release: [
                ".swiftlint.yml": "parent_config: Réglages/team.yml\n",
                "Réglages": "-> Données",
                "Données/team.yml": noCast,
            ],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a parent out of the repository, through a link with an accent in its name",
            main: [".swiftlint.yml": noTodo],
            release: [".swiftlint.yml": "parent_config: App/Réglages/team.yml\n", "App/Réglages": "-> ../../Outside"],
            untracked: ["Outside/team.yml": noCast],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
    ] + absoluteLinks
}
