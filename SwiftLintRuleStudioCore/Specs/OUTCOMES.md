# Desired outcomes

What people should be able to do with SwiftLint Rule Studio, the features that serve each outcome, and what is missing. **Seven of the eight outcomes have features, and one has none:** getting to a project's rules and violations for the first time. In six outcomes the docs also promise something the app doesn't do: [2](#2-i-can-change-a-rule-without-damaging-the-file-people-wrote), [3](#3-i-know-what-a-change-will-do-before-i-make-it), [5](#5-i-can-work-through-the-violations-that-matter), [6](#6-i-can-start-from-a-good-config-or-borrow-one-and-tell-how-good-mine-is), [7](#7-my-config-keeps-working-when-swiftlint-changes) and [8](#8-i-can-get-to-my-projects-rules-and-violations-or-a-plain-reason-why-not).

Use this page to choose what to do next. [What to work on next](#what-to-work-on-next) has the most serious things, of any kind. [What to write next](#what-to-write-next), at the end, is only about features, and the order to write them in.

SwiftLint Rule Studio is for people who look after a `.swiftlint.yml` and want to change it without guessing. Each feature is listed once, under the outcome it mainly serves, though several serve more than one. A *gap* is something the docs promise that no scenario shows. Most gaps have unit or UI tests, so they are missing from the living documentation, not untested. [#391](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/391) lists the 33 that matter most as scenarios to write, and leaves out about 20 minor ones. A *mismatch* is something the docs promise that the app doesn't do, and links to its issue.

Passing scenarios show that the app does what its specs say, not that an outcome is met. So each outcome also has a *met when*, with the evidence so far.

**How far to trust the evidence.** Nearly all of it was measured inside this project, between October and December 2026, and often in one run whose test code wasn't kept. It is about `main`, which is far ahead of the latest release, v1.2.1. One other person has filed issues, two of them, about earlier versions. The gaps and mismatches were found by reading the docs, the features and the code on 29 December 2026, not by using the app. Where something was tried, the page says so.

## What to work on next

The most serious first, as judged from this page on 29 December 2026. The order is a suggestion.

1. **After a save, the app shows old violation counts.** Turn a rule on, and Rule Detail can go on saying "0 violations" in green, though SwiftLint hasn't run with that rule yet. The counts stay old until the user opens or refreshes Violations. This was read in the code, so see it happen in the app first. *Decision first:* should SwiftLint run after every save, as the docs say, or should the app say that its counts are from before the save? *Then a fix, medium if SwiftLint is to run:* only the Violations screen starts it today, and opening that screen must then not start it over. [Issue 390](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/390), [outcome 5](#5-i-can-work-through-the-violations-that-matter).
2. **A save in Rule Detail can remove what people wrote, without showing it first.** Change the number in `warning: 120 # agreed with the team`, and the comment goes, though the user guide says comments stay. Turn a rule off, and its settings go. Version History has the file from before, for someone who notices. *Two decisions first:* should the comment stay when its line changes? And which of the five places that save without a preview should get one: Rule Detail, Rule Audit, Version Check, creating a default config, or restoring a version? *Then a fix:* small for the comment, which is one file of code, and medium for a preview in all five. Rule Detail is the least work, as the preview window and the code that works out the change are there already. Issues [149](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/149) and [388](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/388), outcomes [2](#2-i-can-change-a-rule-without-damaging-the-file-people-wrote) and [3](#3-i-know-what-a-change-will-do-before-i-make-it).
3. **There is no safe copy of the app to download.** The latest release has no app with it, so someone new has to build it, and the README's address for the code is a placeholder. The only app on the releases page is the old 1.1.2, and a save with it deletes custom rules and comments. *Fix, small:* correct one line of the README, and take down one file. *Decision, for the next release:* should it have an app to download? The [launch checklist](../../docs/LAUNCH_CHECKLIST.md#before-posting) puts the App Store edition first, and leaves this optional. No issue yet, [outcome 8](#8-i-can-get-to-my-projects-rules-and-violations-or-a-plain-reason-why-not).
4. **The first-launch wizard suggests installing SwiftLint with Mint, and then doesn't find it.** The rest of the app probably doesn't either, so there would be no rules to show. This stops only a few people, as the wizard recommends Homebrew, which it does look for. *Fix, small:* add Mint's folder to the two places in the code that look for SwiftLint, or stop suggesting Mint. Read in the code, not tried. [Issue 387](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/387), [outcome 8](#8-i-can-get-to-my-projects-rules-and-violations-or-a-plain-reason-why-not).
5. **No check is recorded that the App Store edition can open a project again after a restart.** macOS lets that edition, called Explorer, read only the folders its user has chosen. If it lost that permission, its users would be stopped the second time they open it. *A check by hand, before it goes to the App Store:* the project's tests can't show it. The [launch checklist](../../docs/LAUNCH_CHECKLIST.md#build-and-verify) says what to try, and [issue 121](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/121) has more checks of the same kind, [outcome 8](#8-i-can-get-to-my-projects-rules-and-violations-or-a-plain-reason-why-not).

For features, see [What to write next](#what-to-write-next).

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
- **Mismatch:** the user guide says that a save [keeps the comments people wrote](../../docs/user_guide/USER_GUIDE.md#6-actually-making-changes-the-preview-then-save-flow). Changing a line drops the comment at its end ([#149](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/149), undecided). Some settings, such as a rule's that include a list, are [written out again](Features/saving/keeping_the_file.feature) without their comments and layout.
- **Gaps:**
  - a file that [changes in another app](../../docs/user_guide/USER_GUIDE.md#6-actually-making-changes-the-preview-then-save-flow) while a preview of it is open;
  - [turning on several rules](../../docs/tutorial/TUTORIAL.md#8-bulk-rule-operations) in one save.
- **Met when:** a save changes only the lines the change needs. Not measured on real configs. On 40,000 generated ones, [no value was changed by mistake](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/pull/345). Which lines a save changed was compared only with an earlier version of the app, not with the file as it was before.
  - Before v1.2.1, adding one rule [broke an outside user's config](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/5). That is fixed, with tests.
  - The latest release, v1.2.1, still drops every comment inside a list or a rule's settings, whatever the save is about. The code on `main` keeps those in the parts that a save doesn't change. Both were tried on one made-up file on 29 December 2026.
  - **Not met in some files:** turning a rule off [takes its settings out of the file](Features/rules/toggling_rules.feature), on purpose, and turning it on again doesn't bring them back. A repair can also [drop a built-in rule](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/381) that shares a custom rule's name.

## 3. I know what a change will do before I make it

- **Features:** [rule_audit](Features/auditing/rule_audit.feature), [change_summary](Features/comparison/change_summary.feature), [branch_diff](Features/comparison/branch_diff.feature) and [pull_request_comment](Features/comparison/pull_request_comment.feature).
- **Mismatch:** five places save [without the preview the docs promise](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/388): Rule Detail, Rule Audit, Version Check, creating a default config, and restoring a version.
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
- **Mismatch:** SwiftLint [isn't run again after a save](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/390), a restore, an import or a template, so the list and the counts are out of date until the user opens Violations or refreshes it. Opening Violations while SwiftLint is still running [starts it over](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/402).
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
- **Mismatch:** the wizard [doesn't find a SwiftLint installed with Mint](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/387), which is one of the ways it suggests. From the code, the rest of the app looks in the same places, and then where a shell would find it, which probably misses Mint's folder too.
- **Gaps:**
  - the [first launch](../../docs/tutorial/TUTORIAL.md#first-launch--onboarding-wizard): finding SwiftLint, and choosing a project;
  - what the Explorer edition leaves out, such as [Branch Diff](../../docs/reference/REFERENCE.md#git-branch-diff);
  - that the Explorer edition can open a [recent project](../../docs/reference/REFERENCE.md#recent-workspaces) again after a restart. A scenario shows the list, but not that macOS still lets the app read the folder. That needs [a check by hand](../../docs/LAUNCH_CHECKLIST.md#build-and-verify), and none is recorded.
- **Met when:** someone new gets from the README to their own project's violations without help.
  - **Not met.** The latest release has no app to download, and the README's [`git clone` address](../../README.md#build-from-source) is a placeholder. The one outside user known to have tried [couldn't build it at first](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/4). A fresh copy of the code did build with the README's command on 29 December 2026, on the owner's Mac.
  - The only app on the releases page is [version 1.1.2](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/releases/tag/v1.1.2). When its code saved one change to a made-up file, the custom rules, `line_length: 120`, `strict` and every comment were gone. GitHub counted no downloads of it on 29 December 2026.

## What to write next

This is about features only. [What to work on next](#what-to-work-on-next) has the most serious things of any kind.

Two decisions come first, because the scenarios depend on them:

1. Should SwiftLint run again after a save? ([#390](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/390), outcome 5)
2. Which changes get a preview? ([#388](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/388), outcome 3)

These need no decision, and their code is where the specs can reach it:

3. What an import that replaces the file backs up (outcome 4)
4. A remote config once SwiftLint has fetched it, and that the warning then goes away (outcome 1)
5. That a mark never touches the code, and that Open in Xcode goes to the line (outcome 5)

The first launch (outcome 8) matters most to someone new, but what needs a scenario, finding SwiftLint and not going on without a project, is in the app, which the specs can't reach. It has to move into the Core package first, or be stood in for, as do the rule and violation filters.
