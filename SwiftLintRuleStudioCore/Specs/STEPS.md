# Step vocabulary

The phrases the feature files in `Features/` may use, what each one means to a reader, and what its step definition does. Keep the list small: a new phrase belongs here only when no existing one can say it. Steps describe what a user of the app sees (the config, and what the app says about it), never how the app is built.

The step definitions are in `SwiftLintRuleStudioCoreSpecs/RuleStudioSteps.swift`, with those about comparing in `RuleStudioSteps+Comparing.swift`, exactly the phrases below, and the state a scenario builds up is in `SwiftLintRuleStudioCoreSpecs/RuleStudioWorld.swift`. `SwiftLintRuleStudioCoreSpecs/RuleStudioStepsTests.swift` runs the steps against scenarios that say something false, so a check that stopped checking would fail there. The steps use only the library's public API, with a plain `import SwiftLintRuleStudioCore`, as the app does. Each scenario gets a world of its own, so no scenario sees another's config.

A phrase is literal text with four parameters: `{int}`, `{float}`, `{word}` (anything up to whitespace) and `{string}` (in double or single quotes, which the value leaves out). That is SwiftGherkin's subset of Cucumber Expressions: `(s)` and `/` are literal, not optional text or alternatives, and `\{` stands for a brace. A phrase matches a step's whole text, whatever its keyword. A step two phrases match fails as ambiguous.

## Steps the features use now

### Given

| Phrase | Means | Step definition |
|---|---|---|
| `Given the .swiftlint.yml:` and a `"""yaml` doc string | The one config the app reads, as written. A file the app can't read fails the step. | `YAMLConfigurationEngine.parse(_:)` of the doc string. |
| `Given SwiftLint has these rules:` and a table with the columns `rule` and `kind` | Every rule the app knows, with its kind. The app reads them from the SwiftLint installed here. The steps that compare need them, and fail without. | A `Rule` for each row, given to the comparison as `knownRules`. |
| `Given the .swiftlint.yml of {word}:` and a `"""yaml` doc string | A project's file, for Compare Configs. The word is the project's name. The first project is on the left, the second on the right. | The doc string, written to a file of its own when a step compares the two. |

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When the .swiftlint.yml becomes:` and a `"""yaml` doc string | The file changes to this, however that comes about: a save, an import, a restored version. | `YAMLConfigurationEngine.parse(_:)` of the doc string. The file before it is kept for the change summary. |
| `When the app repairs the file` | The user opens **Review Fix…** on the app's warning and saves the fix. The steps after it are about the saved file. A file the app doesn't warn about fails the step, since the app offers no repair. | `YAMLConfigurationEngine.save(_:to:)` of `normalizedRuleLists()`, over a copy of the file in a temporary folder, then read back. |
| `When the user turns on the {word} rule {word}`, such as `the user turns on the opt-in rule empty_count` | The user turns the rule on in the Rule Browser, Rule Detail or Rule Audit, accepts the change and saves it. The first word is the rule's kind, `standard`, `opt-in` or `analyzer`. A rule that is on already fails the step. | `turnOnRule(_:kind:)`, then `YAMLConfigurationEngine.save(_:to:)` as for a repair. |
| `When the user turns off the {word} rule {word}` | The same, turning it off in the Rule Browser or Rule Detail. A rule that is off already fails the step. | `turnOffRules(_:kind:)`, then the same save. |
| `When the user turns off these rules together:` and a table with the columns `rule` and `kind` | The user selects the rules in the Rule Browser's multi-select mode and disables them in one go. | The same, with every rule in one call. |

The app may refuse to turn a rule on or off. The step that says so has to come next: until it does, every step that looks at the file fails, naming the refusal.

The screens themselves are in the app, which the specs can't reach. They call the same two functions, and their own tests in `SwiftLintRuleStudioTests` show that they do. Rule Detail also saves the severity and options in its form, which no step covers.

### Then

| Phrase | Means | Step definition |
|---|---|---|
| `Then these rules run or not:` and a table with the columns `rule`, `kind` and `runs` | Whether the app says each rule runs under the config. **rule** is its identifier. **kind** is `standard`, `opt-in` or `analyzer`, as SwiftLint has it. **runs** is `yes` or `no`. Only the rules listed are checked. A table with other columns, or with no rules, fails. | `RuleEnablementResolver.isRuleEnabled(_:config:)` for a `Rule` made from the row's name and kind. An analyzer rule is made opt-in too, as `swiftlint rules` reports every one. |
| `Then the app warns that SwiftLint ignores the file` | The red warning above every section: `only_rules` beside `opt_in_rules` or `disabled_rules`. | `ConfigRuleListsProblem(_:)` is `.onlyRulesConflict`. |
| `Then the app warns that these rules are listed twice:` and a table with the column `rule` | The orange warning: the rules in both `only_rules` and `analyzer_rules`, all of them, in `only_rules` order. | `ConfigRuleListsProblem(_:)` is `.analyzerRulesInOnlyRules` with those rules. |
| `Then the app finds nothing to repair` | The app shows neither warning. | `ConfigRuleListsProblem(_:)` is nil. |
| `Then the app refuses, since only_rules would be empty` | The last change was refused, because it would have turned off every rule in `only_rules`. The file is as it was. | The change threw `YAMLConfigError.wouldEmptyOnlyRules`. |
| `Then the app refuses, since SwiftLint ignores the file` | The last change was refused, because the file would still have `only_rules` beside `opt_in_rules` or `disabled_rules`. | The save threw `YAMLConfigError.onlyRulesConflict`. |
| `Then the .swiftlint.yml is now:` and a `"""yaml` doc string | The whole file as the app saved it, every line of it, comments and blank lines too. | The text read back after the save. |
| `Then the change summary shows:` and a table with the columns `section`, `rule` and `line` | The **Summary** tab of the YAML Diff Preview and Version History, for the last change to the file: every entry, in the order shown. **section** is the title on screen. **rule** is the rule an entry is about, and **line** is its text; most entries have only one of the two, and the other cell is empty. A change by any `When` step counts. | `YAMLConfigurationEngine.diff(from:to:)`, then `knowing(_:)` with the rules. |
| `Then the change summary shows no change in what SwiftLint checks` | The same, with no entries. The tab says so in a sentence. | The same. |
| `Then Compare Configs shows:` and a table with the columns `section`, `rule` and `line` | The sections of Compare Configs, the same way. Its counts and the full files aren't covered. Branch Diff compares the same way. | `ConfigComparisonService.compare(config1:label1:config2:label2:knownRules:)`, with the projects' names as the labels. |
| `Then Compare Configs shows no differences` | The same, with no entries. | The same. |

The section titles are the app's, which the specs can't reach, so the step definitions repeat them. If a title changes on screen, change it there and in the features too.

The library doesn't know SwiftLint's rules, so the step can't tell a misspelt rule or a wrong kind: check both with `swiftlint rules` when writing a row.

### Tags

| Tag | Means |
|---|---|
| `@undecided` | The scenario states what happens today, which may not be what should happen. Its comment says what the question is. It runs like any other scenario, and its test case's name ends in `[@undecided]`. |
| `@wip` | The scenario isn't expected to pass yet. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off. |
