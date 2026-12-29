# Desired outcomes

What people should be able to do with SwiftLint Rule Studio, the features that serve each outcome, and what is missing. **Seven of the eight outcomes have features, and one has none:** getting to a project's rules and violations for the first time. In five outcomes the docs also promise something the app doesn't do: [3](#3-i-know-what-a-change-will-do-before-i-make-it), [5](#5-i-can-work-through-the-violations-that-matter), [6](#6-i-can-start-from-a-good-config-or-borrow-one-and-tell-how-good-mine-is), [7](#7-my-config-keeps-working-when-swiftlint-changes) and [8](#8-i-can-get-to-my-projects-rules-and-violations-or-a-plain-reason-why-not).

Use this page to choose the next feature to write. [What to write next](#what-to-write-next) gives an order.

SwiftLint Rule Studio is for people who look after a `.swiftlint.yml` and want to change it without guessing. Each feature is listed once, under the outcome it mainly serves, though several serve more than one. A *gap* is something the docs promise that no scenario shows. Most gaps have unit or UI tests, so they are missing from the living documentation, not untested. [#391](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/391) lists the 33 that matter most as scenarios to write, and leaves out about 20 minor ones. A *mismatch* is something the docs promise that the app doesn't do, and links to its issue.

Passing scenarios show that the app does what its specs say, not that an outcome is met. So each outcome also has a *met when*, with the evidence so far.

**How far to trust the evidence.** Nearly all of it was measured inside this project, between October and December 2026, and often in one run whose test code wasn't kept. It is about `main`, which is far ahead of the latest release, v1.2.1. One other person has filed issues, two of them, about earlier versions. The gaps and mismatches were found by reading the docs, the features and the code on 29 December 2026, not by using the app.

## 1. I can see which rules run on my code, and which file decided it

- **Features:** [rule_enablement](Features/rules/rule_enablement.feature), [custom_rules](Features/rules/custom_rules.feature) and [nearest_config](Features/nested/nearest_config.feature).
- **Gaps:**
  - a [remote config](../../docs/reference/REFERENCE.md#remote-configs), once SwiftLint has fetched it;
  - what the app shows after an [edit in another app](../../docs/reference/REFERENCE.md#editing-swiftlintyml-in-another-app);
  - [finding a rule](../../docs/reference/REFERENCE.md#2-rule-browser), reading what it does, and how many rules the [Dashboard](../../docs/reference/REFERENCE.md#dashboard) says run.
- **Met when:** the app and SwiftLint agree on what runs in every folder of a real project. On [about 1,700 generated projects](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/pull/351) they agreed on the rules checked, wherever SwiftLint linted. The package tests also compare the two, on hand-picked configs. Whether the app names the right file hasn't been checked against SwiftLint, which doesn't say.
  - **Known to be wrong** in some setups, most of them rare: a rule switched off in its own settings (case 4 of [#128](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/128)), [#268](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/268), [#353](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/353) and [#359](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/359).

## 2. I can change a rule without damaging the file people wrote

- **Features:** [toggling_rules](Features/rules/toggling_rules.feature), [rule_options](Features/rules/rule_options.feature), [only_rules_repair](Features/rules/only_rules_repair.feature) and [keeping_the_file](Features/saving/keeping_the_file.feature).
- **Gaps:**
  - a file that [changes in another app](../../docs/user_guide/USER_GUIDE.md#6-actually-making-changes-the-preview-then-save-flow) while a preview of it is open;
  - [turning on several rules](../../docs/tutorial/TUTORIAL.md#8-bulk-rule-operations) in one save.
- **Met when:** a save changes only the lines the change needs. Not measured on real configs. On 40,000 generated ones, [no value was changed by mistake](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/pull/345). Which lines a save changed was compared only with an earlier version of the app, not with the file as it was before.
  - Before v1.2.1, adding one rule [broke an outside user's config](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/5). That is fixed, with tests.
  - **Not met in some files:** changing a line drops the comment at its end ([#149](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/149), undecided). Some settings, such as a rule's that include a list, are [written out again](Features/saving/keeping_the_file.feature) without their comments and layout. A repair can also [drop a built-in rule](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/381) that shares a custom rule's name.

## 3. I know what a change will do before I make it

- **Features:** [rule_audit](Features/auditing/rule_audit.feature), [change_summary](Features/comparison/change_summary.feature), [branch_diff](Features/comparison/branch_diff.feature) and [pull_request_comment](Features/comparison/pull_request_comment.feature).
- **Mismatch:** Rule Detail, Rule Audit and Version Check save [without the preview the docs promise](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/388).
- **Gaps:**
  - that [cancelling a preview](../../docs/reference/REFERENCE.md#yaml-diff-preview) changes nothing, and that Full Diff is what a save writes, which is only checked for templates;
  - [simulating one rule](../../docs/reference/REFERENCE.md#single-rule-simulation), and turning on the safe ones [after an audit](../../docs/user_guide/USER_GUIDE.md#7-the-easy-wins-safe-rules-discovery).
- **Met when:** what the app says beforehand is what SwiftLint reports afterwards. In October 2026, Rule Audit's counts were exact in [all 1,558 comparisons on 12 real repositories](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/pull/87). In December, on [3,576 generated layouts](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/pull/343), it gave no wrong count, and in 276 of them it gave a reason instead of a count.
  - **Known to be wrong** in some setups, most of them rare: Rule Audit in [#223](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/223), [#228](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/228), [#249](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/249) and [#258](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/258), and Branch Diff in [#364](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/364). In the first three, Rule Audit can count too few, so a rule can look safe when it isn't.

## 4. I don't lose work

- **Features:** [backups](Features/history/backups.feature) and [opening_projects](Features/workspaces/opening_projects.feature), which also shows which folders the app opens.
- **Gaps:**
  - [choosing two versions to compare](../../docs/reference/REFERENCE.md#version-history), which one counts as before, and which one the restore button brings back;
  - the backup made when an [import replaces the file](../../docs/reference/REFERENCE.md#import-configuration);
  - an unsaved change that [survives an edit in another app](../../docs/reference/REFERENCE.md#editing-swiftlintyml-in-another-app).
- **Met when:** a save can be undone, and no unsaved change goes without a question. UI tests do both in the Studio app, for changes in Rule Detail. Quitting with unsaved changes [hadn't been tried](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/pull/244) in the running Explorer edition when that was built. The app keeps 50 backups of a config, the oldest and the 49 newest, so after more saves than that, some in between can't be brought back.
  - **Not met for some previews:** one of an import, a template or a migration goes without a question when the user opens another section.

## 5. I can work through the violations that matter

- **Features:** [marking_violations](Features/violations/marking_violations.feature).
- **Mismatch:** SwiftLint [isn't run again after a save](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/390), a restore, an import or a template, so the list and the counts are out of date until the user opens Violations or refreshes it.
- **Gaps:**
  - [filtering the list](../../docs/reference/REFERENCE.md#filter-controls), its counts, and [exporting it](../../docs/reference/REFERENCE.md#export);
  - [Open in Xcode](../../docs/reference/REFERENCE.md#open-in-xcode), which goes to the line, not to the exact column as the docs say;
  - marking several at once, and that [suppressing](../../docs/reference/REFERENCE.md#suppress-action) never touches the code.
- **Met when:** someone gets through a real project's list, fixing or setting aside each one, and their marks last as long as they should. Not measured.

## 6. I can start from a good config, or borrow one, and tell how good mine is

- **Features:** [templates](Features/importing/templates.feature), [merging_configs](Features/importing/merging_configs.feature), [config_links](Features/importing/config_links.feature) and [health_score](Features/health/health_score.feature).
- **Mismatches:** the reference says that running more than about half of the rules [lowers the health score](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/155), and it doesn't. The user guide says the imported config wins a conflict in a merge, but an opt-in rule the file disables [stays off](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/147).
- **Gaps:**
  - most of the nine [templates](../../docs/reference/REFERENCE.md#template-library);
  - [Review Preset Rules](../../docs/reference/REFERENCE.md#configuration-health-score) on the health score's advice;
  - linked configs in [Compare Configs](../../docs/reference/REFERENCE.md#compare-configs).
- **Met when:** a project keeps the config it started from a template or import, and a higher health score means a better config. Neither is measured.

## 7. My config keeps working when SwiftLint changes

- **Features:** [renamed_rules](Features/migration/renamed_rules.feature).
- **Mismatch:** the Migration Assistant [doesn't update renamed options](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/389).
- **Gaps:** that the app lists the rules of [whichever SwiftLint is installed](../../README.md#requirements).
- **Met when:** after an upgrade and a migration, SwiftLint reports what it did before, apart from what SwiftLint itself changed. Not measured with an old and a new version. The app's list of renamed rules is written by hand, and a test checks it against the SwiftLint built into the Explorer edition. So a later rename needs a new version of the app.
  - **Known to be wrong** in a rare setup: a migration can [turn on a nested config's custom rule](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/189).

## 8. I can get to my project's rules and violations, or a plain reason why not

- **Features:** none. [opening_projects](Features/workspaces/opening_projects.feature) shows which folders the app opens, and what it does about a missing `.swiftlint.yml`.
- **Mismatch:** the wizard [doesn't find a SwiftLint installed with Mint](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/387), which is one of the ways it suggests.
- **Gaps:**
  - the [first launch](../../docs/tutorial/TUTORIAL.md#first-launch--onboarding-wizard): finding SwiftLint, and choosing a project;
  - what the Explorer edition leaves out, such as [Branch Diff](../../docs/reference/REFERENCE.md#git-branch-diff).
- **Met when:** someone new gets from the README to their own project's violations without help.
  - **Not met.** The latest release has no app to download, and the README's `git clone` address is a placeholder. The one outside user known to have tried [couldn't build it at first](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/4).

## What to write next

Two decisions come first, because the scenarios depend on them:

1. Should SwiftLint run again after a save? ([#390](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/390), outcome 5)
2. Which changes get a preview? ([#388](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/388), outcome 3)

These need no decision, and their code is where the specs can reach it:

3. What an import that replaces the file backs up (outcome 4)
4. A remote config once SwiftLint has fetched it, and that the warning then goes away (outcome 1)
5. That a mark never touches the code, and that Open in Xcode goes to the line (outcome 5)

The first launch (outcome 8) matters most to someone new, but what needs a scenario, finding SwiftLint and not going on without a project, is in the app, which the specs can't reach. It has to move into the Core package first, or be stood in for, as do the rule and violation filters.
