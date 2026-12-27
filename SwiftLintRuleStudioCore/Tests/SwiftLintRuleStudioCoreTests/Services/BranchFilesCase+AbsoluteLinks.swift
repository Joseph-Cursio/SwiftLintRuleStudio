//
//  BranchFilesCase+AbsoluteLinks.swift
//  SwiftLintRuleStudioTests
//
//  Repositories with links by an absolute path, or out of the repository and back
//

nonisolated extension BranchFilesCase {
    /// Links by an absolute path, and links that lead out of the repository and back.
    static let absoluteLinks: [Self] = [
        Self(
            testDescription: "a parent in a folder that is an absolute link out of the repository, on both",
            main: [".swiftlint.yml": "parent_config: Shared/team.yml\n", "Shared": "-> \(around)/Outside"],
            release: [".swiftlint.yml": "parent_config: Shared/team.yml\n" + noCast, "Shared": "-> \(around)/Outside"],
            untracked: ["Outside/team.yml": noTodo],
            offHere: [], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a config that is an absolute link to a file outside the repository, on the branch",
            main: [".swiftlint.yml": noTodo],
            release: [".swiftlint.yml": "-> \(around)/outside.yml"],
            untracked: ["outside.yml": noCast],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a config that is an absolute link into the repository, on both",
            main: [".swiftlint.yml": "-> \(around)/repo/Config/lint.yml", "Config/lint.yml": noTodo],
            release: [".swiftlint.yml": "-> \(around)/repo/Config/lint.yml", "Config/lint.yml": noCast],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a parent in a folder that is an absolute link into the repository, on both",
            main: [
                ".swiftlint.yml": "parent_config: App/Shared/team.yml\n",
                "App/Shared": "-> \(around)/repo/Config",
                "Config/team.yml": noTodo,
            ],
            release: [
                ".swiftlint.yml": "parent_config: App/Shared/team.yml\n",
                "App/Shared": "-> \(around)/repo/Rules",
                "Rules/team.yml": noCast,
            ],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a config that is an absolute link into the repository, through a link outside it",
            main: [".swiftlint.yml": "-> \(around)/link/lint.yml", "Config/lint.yml": noTodo],
            release: [".swiftlint.yml": "-> \(around)/link/lint.yml", "Config/lint.yml": noCast],
            untracked: ["link": "-> repo/Config"],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a config that is a link to one outside the repository that leads back into it",
            main: [".swiftlint.yml": "-> ../link.yml", "Config/lint.yml": noTodo],
            release: [".swiftlint.yml": "-> ../link.yml", "Config/lint.yml": noCast],
            untracked: ["link.yml": "-> repo/Config/lint.yml"],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a config in a folder only the branch has, through a link outside the repository",
            main: [".swiftlint.yml": noTodo],
            release: [".swiftlint.yml": "-> \(around)/link/lint.yml", "Config/lint.yml": noCast],
            untracked: ["link": "-> repo/Config"],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a config in a folder that is another link on the branch, through a link outside it",
            main: [
                ".swiftlint.yml": "-> \(around)/link/lint.yml",
                "Config": "-> One",
                "One/lint.yml": noTodo,
                "Two/lint.yml": "disabled_rules: [colon]\n",
            ],
            release: [
                ".swiftlint.yml": "-> \(around)/link/lint.yml",
                "Config": "-> Two",
                "One/lint.yml": "disabled_rules: [comma]\n",
                "Two/lint.yml": noCast,
            ],
            untracked: ["link": "-> repo/Config"],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a project opened through a link that goes into the repository, out and in again",
            main: [".swiftlint.yml": own, "team.yml": noTodo],
            release: [".swiftlint.yml": own, "team.yml": noCast],
            untracked: ["link": "-> repo/./../repo/."],
            project: "link",
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a project opened through a link to the folder around the repository, by way of it",
            main: [".swiftlint.yml": own, "team.yml": noTodo],
            release: [".swiftlint.yml": own, "team.yml": noCast],
            untracked: ["link": "-> repo/.."],
            project: "link/repo",
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a parent outside the repository, a link that goes through it and out again",
            main: [".swiftlint.yml": "parent_config: ../link.yml\n"],
            release: [".swiftlint.yml": "parent_config: ../link.yml\n" + noCast],
            untracked: ["link.yml": "-> repo/../outside.yml", "outside.yml": noTodo],
            offHere: [], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a config that is an absolute link, on the branch, to a file git doesn't track",
            main: [".swiftlint.yml": noTodo],
            release: [".swiftlint.yml": "-> \(around)/repo/Fetched/lint.yml"],
            untracked: ["repo/Fetched/lint.yml": noCast],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
        Self(
            testDescription: "a config that is a link out of the repository and back, on both",
            main: [".swiftlint.yml": "-> ../repo/Config/lint.yml", "Config/lint.yml": noTodo],
            release: [".swiftlint.yml": "-> ../repo/Config/lint.yml", "Config/lint.yml": noCast],
            offHere: ["todo"], offOnRelease: ["force_cast"]
        ),
    ]
}
