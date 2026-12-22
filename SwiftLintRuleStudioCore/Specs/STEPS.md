# Step vocabulary

The phrases the feature files in `Features/` may use, what each one means to a reader, and what its step definition does. Keep the list small: a new phrase belongs here only when no existing one can say it. Steps describe what a user of the app sees (the config, and what the app says about it), never how the app is built.

The step definitions are in `SwiftLintRuleStudioCoreSpecs/RuleStudioSteps.swift` and, for one part of the app each, the `RuleStudioSteps+….swift` files beside it, such as `RuleStudioSteps+Importing.swift`. They are exactly the phrases below. The state a scenario builds up is in `RuleStudioWorld.swift`, split up the same way, and its files are in a temporary folder of its own, which `ScenarioFiles.swift` makes and removes. `RuleStudioStepsTests.swift` and its `+` files run the steps against scenarios that say something false, so a check that stopped checking would fail there. The steps use only the library's public API, with a plain `import SwiftLintRuleStudioCore`, as the app does. Each scenario gets a world of its own, so no scenario sees another's config.

A phrase is literal text with four parameters: `{int}`, `{float}`, `{word}` (anything up to whitespace) and `{string}` (in double or single quotes, which the value leaves out). That is SwiftGherkin's subset of Cucumber Expressions: `(s)` and `/` are literal, not optional text or alternatives, and `\{` stands for a brace. A phrase matches a step's whole text, whatever its keyword. A step two phrases match fails as ambiguous.

## Steps the features use now

### Given

| Phrase | Means | Step definition |
|---|---|---|
| `Given the .swiftlint.yml:` and a `"""yaml` doc string | The one config the app reads, as written. A file the app can't read fails the step. | `YAMLConfigurationEngine.parse(_:)` of the doc string. |
| `Given SwiftLint has these rules:` and a table with the columns `rule` and `kind`, and `category` if the scenario is about the health score | Every rule the app knows, with its kind, and its category, such as `idiomatic`. The app reads them from the SwiftLint installed here. The steps that compare or score need them, and fail without. The Config Map's steps do without, but then its notices say so where a rule's kind matters. | A `Rule` for each row, given to the comparison as `knownRules` and to the Config Map as `RuleKinds`. |
| `Given the .swiftlint.yml of {word}:` and a `"""yaml` doc string | A project's file, for Compare Configs. The word is the project's name. The first project is on the left, the second on the right. | The doc string, written to a file of its own when a step compares the two. |
| `Given the project has no .swiftlint.yml` | The project the app has open has no file yet. A scenario that has given it one fails the step. | Nothing is written. |
| `Given the file {word}:` and a `"""yaml` doc string | A file of the project, for the Config Map, or one the `.swiftlint.yml` pulls in. The word is its path from the project's folder, such as `Tests/.swiftlint.yml`, or `../Shared/base.yml` for one outside it. It may be one the app can't read. | The doc string, written to that path. The other steps read the project's own file only after `Given the .swiftlint.yml:`. Whether rules run, turning one on or off, Version Check, the Migration Assistant and the health score also read the files it pulls in. |
| `Given a config to import:` and a `"""yaml` doc string | The config at the URL the user types into Import Config. | Kept, and given to the importer by a fetcher that needs no network. |
| `Given SwiftLint {word} is installed` | The version of the SwiftLint the app runs, such as `0.65.1`. The steps about the Migration Assistant and Version Check need it, and fail without. | Kept, and given to both as the current version. |
| `Given it is {word}` | The time by the app's clock, such as `09:00:05`, always on the same day. The clock starts at `09:00:00` and stands still until a step moves it. Also used as a `When`. | Kept, and given to each save and restore as its time. |
| `Given the project folder has these backups:` and a table with the columns `taken` and `file` | The backups an earlier version of the app left beside the `.swiftlint.yml`: when each was taken, by the same clock, and its text. | Each row written to `.swiftlint.yml.<seconds>.backup` in the project's folder. |
| `Given nothing can go to the Trash` | macOS refuses to move the project's files to the Trash. | The service's `discard` throws. Otherwise it removes the file, so the specs never use the real Trash. |

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When the .swiftlint.yml becomes:` and a `"""yaml` doc string | The file changes to this, however that comes about: a save, an import, a restored version. | `YAMLConfigurationEngine.parse(_:)` of the doc string. The file before it is kept for the change summary. |
| `When the app repairs the file` | The user opens **Review Fix…** on the app's warning and saves the fix. The steps after it are about the saved file. A file the app doesn't warn about fails the step, since the app offers no repair. | `YAMLConfigurationEngine.save(_:to:)` of `normalizedRuleLists()`, over a copy of the file in a temporary folder, then read back. |
| `When the user turns on the {word} rule {word}`, such as `the user turns on the opt-in rule empty_count` | The user turns the rule on in the Rule Browser, Rule Detail or Rule Audit, accepts the change and saves it. The first word is the rule's kind, `standard`, `opt-in` or `analyzer`. A rule that is on already fails the step. | `turnOnRule(_:kind:)` and `checkLinkedConfigs(allow:enabled:)`, then `YAMLConfigurationEngine.save(_:to:)` as for a repair. |
| `When the user turns off the {word} rule {word}` | The same, turning it off in the Rule Browser or Rule Detail. A rule that is off already fails the step. | `turnOffRules(_:kind:)` and the same check, then the same save. |
| `When the user turns off these rules together:` and a table with the columns `rule` and `kind` | The user selects the rules in the Rule Browser's multi-select mode and disables them in one go. | The same, with every rule in one call. |
| `When the user sets the severity of {word} to {word}` | The user selects the rule in the Rule Browser's multi-select mode and uses **Set Severity**, with `warning` or `error`. The severity the file already has fails the step, since nothing would change. The rule is taken to be a standard one; for another, use the step below. | `setSeverity(_:of:)`, then the same save. |
| `When the user sets the severity of these rules to {word}:` and a table with the columns `rule` and `kind` | The same, with several rules selected. | The same, with every rule in one call. |
| `When the user saves these settings of {word}:` and a table with the columns `setting` and `value` | The user changes these in Rule Detail's form and saves, all at once. `severity` is the rule's severity, and anything else one of its options. An empty **value** puts the setting back to its default, which takes it out of the file. The rule is taken to be on. Settings the file already has fail the step. | `setSettings(_:of:)` with the rule's `settings(of:)`, its severity and `parameters` changed, then the same save. A value is a number, `true` or `false`, a list such as `[x, y]`, or text. |
| `When the user applies the migration from SwiftLint {word}` | The user gives this as the previous version in the Migration Assistant, then previews the plan and applies it. A plan with no Auto step fails the step, since there is nothing to apply. | `MigrationAssistant.detectMigrations(config:fromVersion:toVersion:)` and `applyMigration(_:to:)`, then the same save. |
| `When the user fixes the renamed rule {word} in Version Check` | The user clicks **Fix** beside the rule, given by its old name. A rule Version Check doesn't list as renamed fails the step. **Fix All Renames** does the same for each rule in turn. | `renameRule(_:to:)`, then the same save. |
| `When the user imports it with {word}` | The user fetches the config to import, chooses `Merge` or `Replace`, and clicks **Apply Import**. | `ConfigImportService.fetchAndPreview(from:currentConfigPath:)`, then `applyImport(preview:mode:to:)` over the file, then read back. |
| `When each minute the user saves line_length, from {int} to {int}` | The user saves many times: each number in turn as the only setting of `line_length`, a minute after the save before. The clock moves a minute first. | The save of `the user saves these settings of line_length:`, once for each number. |
| `When the user restores the backup from {word}` | The user picks the backup taken at this time in Version History and restores it. A time with no backup fails the step. | `ConfigVersionHistoryService.restoreBackup(_:to:)`. |
| `When the user keeps only the last {int} backups` | The user picks **Keep Last 5**, **10** or **20** in Version History's Prune menu. Any other number fails the step. | `pruneOldBackups(for:keepCount:)`. |
| `When the user moves the backups out of the project` | The user clicks **Move Out of Project** in Version History. A project folder with no backups fails the step, since the app doesn't offer it. | `moveLegacyBackups(for:)`. |

The app may refuse to change the file. The step that says so has to come next: until it does, every step that looks at the file fails, naming the refusal. The same goes for rules the app leaves out of a change.

The screens themselves are in the app, which the specs can't reach. They call the same functions, and their own tests in `SwiftLintRuleStudioTests` show that they do. Rule Detail leaves out an option whose value is the rule's default. The specs don't know the defaults, so a feature says so with an empty value.

### Then

| Phrase | Means | Step definition |
|---|---|---|
| `Then these rules run or not:` and a table with the columns `rule`, `kind` and `runs` | Whether the app says each rule runs under the config. **rule** is its identifier. **kind** is `standard`, `opt-in` or `analyzer`, as SwiftLint has it. **runs** is `yes` or `no`. Only the rules listed are checked. A table with other columns, or with no rules, fails. | `RuleEnablementResolver.isRuleEnabled(_:config:)` for a `Rule` made from the row's name and kind. An analyzer rule is made opt-in too, as `swiftlint rules` reports every one. |
| `Then the app warns that SwiftLint ignores the file` | The red warning above every section: `only_rules` beside `opt_in_rules` or `disabled_rules`. | `ConfigRuleListsProblem(_:)` is `.onlyRulesConflict`. |
| `Then the app warns that these rules are listed twice:` and a table with the column `rule` | The orange warning: the rules in both `only_rules` and `analyzer_rules`, all of them, in `only_rules` order. | `ConfigRuleListsProblem(_:)` is `.analyzerRulesInOnlyRules` with those rules. |
| `Then the app finds nothing to repair` | The app shows neither warning. | `ConfigRuleListsProblem(_:)` is nil. |
| `Then the app refuses, since only_rules would be empty` | The last change was refused, because it would have turned off every rule in `only_rules`. The file is as it was. | The change threw `YAMLConfigError.wouldEmptyOnlyRules`. |
| `Then the app refuses, since SwiftLint ignores the file` | The last change was refused, because the file would still have `only_rules` beside `opt_in_rules` or `disabled_rules`. | The change or its save threw `YAMLConfigError.onlyRulesConflict`. |
| `Then the app refuses, since {word} decides` | The last change was refused, because this file, pulled in with `child_config`, turns the rule on or off whatever the `.swiftlint.yml` says. The word is its path from the project's folder. | `checkLinkedConfigs(allow:enabled:)` threw `YAMLConfigError.decidedByChildConfigs`. |
| `Then the app leaves out these rules, since they are off:` and a table with the column `rule` | The rules the last **Set Severity** skipped, all of them, in the order they were given. The app names them in the preview, or in an alert if it skipped every one. | What `setSeverity(_:of:)` returned. |
| `Then the .swiftlint.yml is now:` and a `"""yaml` doc string | The whole file as the app saved it, every line of it, comments and blank lines too. | The text read back after the save. |
| `Then the change summary shows:` and a table with the columns `section`, `rule` and `line` | The **Summary** tab of the YAML Diff Preview and Version History, for the last change to the file: every entry, in the order shown. **section** is the title on screen. **rule** is the rule an entry is about, and **line** is its text; most entries have only one of the two, and the other cell is empty. A change by any `When` step counts. | `YAMLConfigurationEngine.diff(from:to:)`, then `knowing(_:)` with the rules. |
| `Then the change summary shows no change in what SwiftLint checks` | The same, with no entries. The tab says so in a sentence. | The same. |
| `Then Compare Configs shows:` and a table with the columns `section`, `rule` and `line` | The sections of Compare Configs, the same way. Its counts and the full files aren't covered. Branch Diff compares the same way. | `ConfigComparisonService.compare(config1:label1:config2:label2:knownRules:)`, with the projects' names as the labels. |
| `Then Compare Configs shows no differences` | The same, with no entries. | The same. |
| `Then the Migration Assistant, from SwiftLint {word}, plans:` and a table with the columns `tag` and `step` | The Migration Plan for the file, given this as the previous version: every step, in the order shown. **tag** is `Auto` or `Manual`, as beside the step, and **step** is its text. | `MigrationAssistant.detectMigrations(config:fromVersion:toVersion:)`. |
| `Then the Migration Assistant, from SwiftLint {word}, plans nothing` | The app says no migrations are needed. | The same. |
| `Then Version Check reports:` and a table with the columns `section`, `rule` and `label` | Every issue, in the order shown. **section** is the title on screen. **label** is the text beside the rule, or for a renamed rule the arrow and its new name. A deprecated rule has none. The explanation under a rule isn't covered, and neither are the new rules, which have a step of their own. | `VersionCompatibilityChecker.checkCompatibility(config:swiftLintVersion:)`. |
| `Then Version Check finds no issues` | The same, with no issues. | The same. |
| `Then Version Check offers these rules as new or not:` and a table with the columns `rule` and `offered` | Whether each rule is under **New Rules Available**: `yes` or `no`. Only the rules listed are checked, since the list is long. | The same report's `availableNewRules`. |
| `Then the import preview warns:` and a table with the column `warning` | Every warning Import Config shows once it has fetched the config, in order. | `ConfigImportService.fetchAndPreview(from:currentConfigPath:)`, its `validationErrors`. |
| `Then the import preview calls it valid` | The preview says **Valid**, with no warning. | The same, with none. |
| `Then the import preview counts these changes for {word}:` and a table with the column `change` | Every line under **Changes from Current Config** with `Merge` or `Replace` chosen, in the order shown. It needs the rules. | The preview's `diffs` for that mode, then `knowing(_:)` with the rules, counted as the app's `RuleChangeSummary` does. |
| `Then the import preview has no count for {word}` | The preview leaves that section out for `Merge` or `Replace`: there is no file to compare with, or the app would refuse the import. | The same `diffs`, with none for that mode. |
| `Then the Config Map lists these folders:` and a table with the columns `folder` and `notes` | Every folder in the Config Map's list, in order. **notes** is all its row says besides the name, as VoiceOver reads it: what the file changes, whether it is not in effect, which file it replaces, which files it pulls in, and `ineffective exclusions` for the yellow triangle. | `ConfigTreeDiscovery.discover(in:)`, then `ConfigMapPresenter.treeRows(for:)`. |
| `Then the layer chain for {word} is {string}` | The files that apply in the folder, joined by ` ▸ ` as in the Config Map. The word is the folder's path from the project's folder, or `root` for that folder itself, here and in the three steps below. The Config Map offers only the folders it lists, but the steps answer for any. | `ResolvedConfigurationEngine.resolve(at:in:ruleKinds:)`, then `ConfigMapPresenter.display(for:in:)`. |
| `Then the Config Map shows these settings for {word}:` and a table with the columns `rule`, `state`, `detail` and `set by` | Every row under **Settings in effect here**, in order. **detail** is the small text under the state, and mostly empty. Which rules `all` names, and whether a setting's rule has to be opted in, come from `Given SwiftLint has these rules:`. | The same, its `ruleRows`. |
| `Then the Config Map says about {word}:` and a table with the column `notice` | Every notice above those settings, in order. | The same, its notices. |
| `Then the Config Map has nothing to say about {word}` | The same, with no notice. | The same. |
| `Then Version History lists these backups:` and a table with the columns `taken` and `file` | Every backup, newest first: when it was taken, by the app's clock, and its whole text. | `ConfigVersionHistoryService.listBackups(for:)`, then `loadBackup(_:)` for each. |
| `Then Version History lists no backups` | The same, with none. | The same. |
| `Then Version History lists {int} backups` | How many there are. | The same, counted. |
| `Then Version History has a backup of these files or not:` and a table with the columns `file` and `listed` | Whether one of the backups has this text: `yes` or `no`. Only the texts listed are checked, for when the backups are too many to write out. | The same, searched. |
| `Then the project folder has {int} backups` | How many Version History says are in the project folder. | `legacyBackupCount(for:)`. |
| `Then health scores are graded:` and a table with the columns `from`, `to`, `grade` and `name` | The grade of every score from 100 down to 0, one row for each range. | `HealthGrade.from(score:)` for each. |
| `Then the health score changes:` and a table with the columns `part` and `change` | What the last change to the file did to the Health Score, then to each of its five parts, in the Dashboard's order: `up` or `down`. A part that stayed as it was isn't listed, and one that moved has to be. It needs the rules, with their categories. | `ConfigurationHealthAnalyzer.analyze(config:knownRules:)` for the file before and after. |
| `Then the health score doesn't change` | The same, with nothing that moved. | The same. |
| `Then the app recommends:` and a table with the columns `priority` and `title` | Every recommendation under the score, in order. Their descriptions have a step of their own. It needs the rules too. | The report's `recommendations`. |
| `Then the app recommends nothing` | The same, with none. | The same. |
| `Then the recommendation {string} says {string}` | The text under the recommendation with this title. | The same, its `description`. |

The section titles are the app's, which the specs can't reach, so the step definitions repeat them, and the words of the import preview's counts and the Config Map's notes too. If one changes on screen, change it there and in the features too.

The library doesn't know SwiftLint's rules, so the step can't tell a misspelt rule or a wrong kind: check both with `swiftlint rules` when writing a row.

### Tags

| Tag | Means |
|---|---|
| `@undecided` | The scenario states what happens today, which may not be what should happen. Its comment says what the question is. It runs like any other scenario, and its test case's name ends in `[@undecided]`. |
| `@wip` | The scenario isn't expected to pass yet. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off. |
