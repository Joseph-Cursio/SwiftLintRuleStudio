//
//  ResolvedConfigCLIAgreementTests+UnderPrivate.swift
//  SwiftLintRuleStudioCoreTests
//
//  What SwiftLint reports in a workspace under `/private` when it drops the root configuration.
//

extension ResolvedConfigCLIAgreementTests {
    /// Under `/private`, SwiftLint applies the root config all the same, but not its `excluded`: ``refused``, but for
    /// what is wrong in the root config itself, where it stops with an error.
    nonisolated static let refusedUnderPrivate = refused
        .filter { !$0.name.contains("its own") && $0.files[".swiftlint.yml"]?.contains("variable_name") == false }
        .map { testCase in
            CLIAgreementCase(
                name: testCase.name,
                files: testCase.files,
                reports: ["Sources": ["force_cast"], "Generated": ["force_cast"], "Sub": ["todo"]]
            )
        } + [
            CLIAgreementCase(
                name: "a parent that isn't YAML, and opt-in rules in the root config",
                files: [
                    ".swiftlint.yml": "parent_config: ../Shared/base.yml\nopt_in_rules: [empty_count]\n"
                        + "included: [Sources]\n",
                    "../Shared/base.yml": broken,
                ],
                reports: Dictionary(uniqueKeysWithValues: folders.map { ($0, rules) })
            ),
            CLIAgreementCase(
                name: "beside a child that isn't YAML, one in a folder applies there in place of the root config",
                files: [
                    ".swiftlint.yml": "child_config: Sub/.swiftlint.yml\nopt_in_rules: [empty_count]\n",
                    "Sub/.swiftlint.yml": "child_config: ../strict.yml\ndisabled_rules: [todo]\n",
                    "strict.yml": broken,
                ],
                reports: ["Sources": rules, "Generated": rules, "Sub": ["force_cast"]]
            ),
        ]
}
