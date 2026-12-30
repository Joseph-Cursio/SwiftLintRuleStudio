# Specs: living documentation

What SwiftLint Rule Studio does with a project's `.swiftlint.yml` and with the violations SwiftLint reports, written as Gherkin scenarios that run as tests, so the documentation can't quietly become wrong. Each scenario gives a config or a report and says exactly what the app makes of it.

**Status: executed by `swift test`.** Every scenario is a test case of the `SwiftLintRuleStudioCoreSpecs` target, run against the library the app is built on. A file that doesn't parse fails the run, naming its file and line, rather than being left out. The repo has no CI, so the specs run when somebody runs the package's tests, which `scripts/ci_test.sh` does.

## Running them

From the repo's root:

```
swift test --package-path SwiftLintRuleStudioCore                                                # with the unit tests
swift test --package-path SwiftLintRuleStudioCore --filter '^SwiftLintRuleStudioCoreSpecs\.'     # the specs alone
```

Each scenario's test case is named by its file, line and name, such as `rule_enablement.feature:60 A rule listed as both on and off is off`; an outline's line is its example row's. A failure says which step failed and why, with the feature's rows beside the actual ones, and points at the step's line in the `.feature` file, so Xcode opens the feature there. A step no definition matches fails too, with the definition to write, and so does a scenario with no steps.

## Layout

```
Specs/
  README.md                        this file
  OUTCOMES.md                      what users should be able to do, the features behind each outcome, and the gaps
  STEPS.md                         the step vocabulary: every phrase a feature may use, and what it does
  Features/
    auditing/                      what Rule Audit says turning a rule on would cost, and when it can't say
    comparison/                    what the app says differs between two configs, and writes about it for a pull request
    health/                        what moves the health score, and what the app recommends
    history/                       which backups the app takes and keeps, and what a restore does
    importing/                     which links a config is fetched from, and what importing it, or applying a template, leaves in the file
    migration/                     what the app does about rules SwiftLint renamed, deprecated or removed
    nested/                        which of a project's files apply in each of its folders
    rules/                         which rules run, and the lists that decide it
    saving/                        what a save changes in the file, and what it leaves as it was
    violations/                    which violations the app lists, and what becomes of the user's marks on them
    workspaces/                    which projects the app opens, and what becomes of unsaved changes when the user leaves one
  SwiftLintRuleStudioCoreSpecs/    the test target: the step definitions, their own tests, and the tests that run every feature
```

`Specs/` is inside the package, not at the repo's root, because SwiftPM takes no target from outside the package's folder.

[OUTCOMES.md](OUTCOMES.md) groups the features by what they let a user do, and says what is missing. `OutcomesPageTests` fails when the page leaves out a feature, or links to one that isn't there.

So far:

- [rules/rule_enablement.feature](Features/rules/rule_enablement.feature): whether a rule runs under a config, and how the rule lists, the rule's kind, deprecated names and a rule's own settings decide it.
- [rules/custom_rules.feature](Features/rules/custom_rules.feature): which of the rules a project defines under `custom_rules` run, and what the app says when one has the name of a rule SwiftLint has, or had.
- [rules/only_rules_repair.feature](Features/rules/only_rules_repair.feature): which files the app warns about, because `only_rules` clashes with another list, and what its repair makes of them.
- [rules/toggling_rules.feature](Features/rules/toggling_rules.feature): which list a rule joins or leaves when it is turned on or off, when the app refuses, and what becomes of the rule's settings.
- [rules/rule_options.feature](Features/rules/rule_options.feature): which options Rule Detail offers for a rule, what it shows for each, and which of them a save writes.
- [comparison/change_summary.feature](Features/comparison/change_summary.feature): what the change summary says a change does to the rules SwiftLint runs, their settings and the paths, and how Compare Configs shows the same differences between two projects.
- [comparison/branch_diff.feature](Features/comparison/branch_diff.feature): which branches and tags Branch Diff offers, and which files it compares.
- [comparison/pull_request_comment.feature](Features/comparison/pull_request_comment.feature): the comment **Copy for PR** writes about a change, and how GitHub shows it.
- [migration/renamed_rules.feature](Features/migration/renamed_rules.feature): which renamed, deprecated and removed rules the Migration Assistant and Version Check find, from which version of SwiftLint on, and what a migration does to the file.
- [importing/merging_configs.feature](Features/importing/merging_configs.feature): what Merge and Replace leave in the file, what Merge leaves out, when the app refuses, and what the preview warns about.
- [importing/config_links.feature](Features/importing/config_links.feature): which links Import Config fetches, the address it fetches for a GitHub or Gist page, and what it says when there is no config to show.
- [importing/templates.feature](Features/importing/templates.feature): what applying a template from the Template Library leaves in the file, and where the old one goes.
- [saving/keeping_the_file.feature](Features/saving/keeping_the_file.feature): which lines a change to a rule's severity or options writes again, which stay as they were, and which files are written out again in full.
- [nested/nearest_config.feature](Features/nested/nearest_config.feature): which of a project's files apply in a folder, and what the Config Map says about them: the file that decided each setting, and the files and paths that have no effect there.
- [history/backups.feature](Features/history/backups.feature): when a save makes a backup, which 50 the app keeps, what a restore does, and what becomes of the backups an earlier version of the app left in the project.
- [health/health_score.feature](Features/health/health_score.feature): the grade of each score, what raises and lowers each of its five parts, and which recommendations appear.
- [auditing/rule_audit.feature](Features/auditing/rule_audit.feature): which violations Rule Audit counts for a rule that is off, which rules it calls safe, and when it counts nothing and says why.
- [violations/marking_violations.feature](Features/violations/marking_violations.feature): which violations are listed after an analysis, how long a violation stays suppressed or resolved, how the user takes that back, and what the Dashboard and Rule Detail count.
- [violations/running_swiftlint.feature](Features/violations/running_swiftlint.feature): when the app runs SwiftLint without being asked, so that those counts follow each change to the `.swiftlint.yml`.
- [workspaces/opening_projects.feature](Features/workspaces/opening_projects.feature): which folders the app opens, what Recent Workspaces lists, when the app offers to create a `.swiftlint.yml`, and what it asks about unsaved changes when the user opens another project or quits.

The parser and runner are [SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin)'s, not Cucumber's: a package with no dependencies of its own, which only the specs' target uses, so neither the app nor the `SwiftLintInProcessBackend` package fetches it. It reads English keywords only, and its step phrases are a subset of Cucumber Expressions (STEPS.md says which). It is stricter than Cucumber wherever a slip would let a scenario pass having checked nothing: a scenario with no steps fails, an outline needs at least one example row, and a line under a Scenario, Background or Examples that looks like a step or keyword written wrongly (`then` in lower case, `Scenario` without its colon) is a parse error, not description.

## Reading a feature

- A `Rule:` groups the scenarios that show one rule of the app's behaviour. A lint rule is always called by its identifier, such as `force_cast`, or "a rule" in a sentence.
- A feature states what the app does. A comment above a scenario says where SwiftLint does something else.
- `@undecided` marks a scenario that states what happens today, which may not be what should happen. Its comment says what the question is. It runs like any other.
- `@wip` marks a scenario that isn't expected to pass yet. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off.
- Both need a full link to their issue in a comment just above the tag. `OpenScenarioTests` fails for one that has none.

## What they don't check

The specs run the app's code, not SwiftLint. That the two agree is checked by `RuleListsSwiftLintAgreementTests` in `SwiftLintInProcessBackend`, which links SwiftLint and compares every rule it has under each of its configs. The `ResolvedConfig…AgreementTests` suites beside it do the same for nested configs. A change to how SwiftLint reads a config would fail there, not here. In the same package, `DeprecationDataTests` checks the app's list of old names against the rules the linked SwiftLint has.

Rule Audit counts what SwiftLint reports, so for its scenarios `StandInSwiftLint.swift` takes SwiftLint's place. It reports the violations a scenario gives, where the configs in the audit's copy of the project run the rule, and reads those configs as the Config Map does. That the audit agrees with SwiftLint is checked by the simulation tests in `SwiftLintRuleStudioCoreTests`, which run the installed `swiftlint`, and in `SwiftLintInProcessBackend`.

The scenarios about a rule's options give the text SwiftLint prints for the rule, taken from SwiftLint 0.65.1, and the stand-in hands that to the app too. No test compares it with the SwiftLint installed.

Import Config's scenarios about links fetch from `StandInWeb.swift`, not the web. They check which address the app asks for, and no test checks that GitHub has a file there: try a real link before you write a row. The stand-in reports a timeout at once, so the 30 seconds aren't checked either.

Branch Diff's scenarios run the real `git`, in a repository `ScenarioRepository.swift` makes in the scenario's own folder.

The scenarios about violations give SwiftLint's report themselves, and the same stand-in hands it to the app. Those about when SwiftLint runs give the project's Swift files instead, as for Rule Audit, so that the report follows the `.swiftlint.yml`. Each screen that changes the file has to tell the app so. The specs can't reach the screens and do it for them, so a screen that forgets isn't noticed here. The database is the app's own, in the scenario's folder.
