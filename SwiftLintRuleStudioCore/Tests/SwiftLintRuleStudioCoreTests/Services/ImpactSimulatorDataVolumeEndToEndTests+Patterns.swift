//
//  ImpactSimulatorDataVolumeEndToEndTests+Patterns.swift
//  SwiftLintRuleStudioCoreTests
//
//  The layouts whose `included` has a pattern through `/System/Volumes/Data`, or a link on the way.
//

extension ImpactSimulatorDataVolumeEndToEndTests {
    /// Each folder and file a pattern matches is read on its own.
    nonisolated static let patterns = [
        Layout(
            testDescription: "a pattern for a folder beside the workspace",
            config: "included: [., \"<data>/k*\"]\nexcluded: [none]\n",
            violations: withKit
        ),
        Layout(
            testDescription: "a pattern for the workspace",
            config: "included: [\"<data>/top/*\"]\nexcluded: [Gen]\n",
            violations: ["top/ws/A.swift"]
        ),
        Layout(
            testDescription: "a pattern for a file and a folder that another entry names",
            config: "included: [<data>/top/ws/Gen, \"<data>/top/ws/*\"]\nexcluded: [none]\n",
            violations: ["<data>/top/ws/A.swift", "top/ws/Gen/G.swift"]
        ),
        Layout(
            testDescription: "a pattern for files further down, which SwiftLint has without the prefix",
            config: "included: [., \"<data>/top/ws/**/*.swift\"]\n",
            violations: ["<data>/top/ws/A.swift"] + own
        ),
        Layout(
            testDescription: "an exclusion takes files a pattern finds further down",
            config: "included: [\"<data>/top/ws/**/*.swift\"]\nexcluded: [Gen]\n",
            violations: ["<data>/top/ws/A.swift"]
        ),
        Layout(
            testDescription: "a pattern for a folder whose name is one",
            config: "included: [A.swift, \"<data>/top/ws/Ol*\"]\nexcluded: [none]\n",
            files: ["top/ws/Old [1]/O.swift"],
            violations: ["top/ws/A.swift", "top/ws/Old [1]/O.swift"]
        ),
        Layout(
            testDescription: "a pattern for a folder with the name of a file, which an exclusion has too",
            config: "included: [A.swift, \"<data>/top/ws/D*\"]\nexcluded: [Dir.swift]\n",
            files: ["top/ws/Dir.swift/D.swift"],
            violations: ["top/ws/A.swift", "top/ws/Dir.swift/D.swift"]
        ),
        Layout(
            testDescription: "a folder with the name of a file, which a child config excludes",
            config: "included: [A.swift, <data>/top/ws/Dir.swift]\nchild_config: more.yml\n",
            more: "excluded: [Dir.swift]\n",
            files: ["top/ws/Dir.swift/D.swift", "top/ws/Dir.swifs/D.swift"],
            violations: ["top/ws/A.swift", "top/ws/Dir.swift/D.swift"]
        ),
        Layout(
            testDescription: "a pattern for a link to a folder",
            config: "included: [A.swift, \"<data>/li*\"]\nexcluded: [none]\n",
            violations: ["top/ws/A.swift"]
        ),
        Layout(
            testDescription: "an exclusion by a link on the way doesn't take the folder it leads to",
            config: "included: [A.swift, <data>/link/ws/Gen]\nexcluded: [../../link/ws/Gen]\n",
            violations: own
        ),
        Layout(
            testDescription: "an exclusion by the real path takes a folder named through a link",
            config: "included: [A.swift, <data>/link/ws/Gen]\nexcluded: [Gen]\n",
            violations: ["top/ws/A.swift"]
        ),
        Layout(
            testDescription: "braces without a wildcard are a name, here of nothing",
            config: "included: [A.swift, \"<data>/{kit,top}\", \"../{b}\"]\nexcluded: [none]\n",
            violations: ["top/ws/A.swift"]
        ),
    ]
}
