# SwiftLint Rule Studio

## WARNING
I've  been vibe-coding this: the parts worth looking at are (1) where you can view a rule at a time, and (2) the "disabled rule audit" which trial-runs all the inactive rules, one by one, and gives you a count of how many issues it finds (per rule).

## Introduction
A native macOS application that puts a friendly graphical interface on top of the wonderful [SwiftLint](https://github.com/realm/SwiftLint) project. SwiftLint Rule Studio does **not** replace SwiftLint — it is simply a GUI front end that makes SwiftLint easier to explore, configure, and manage for individuals and teams.

**Platform:** macOS 14.0 (Sonoma) or later
**License:** MIT
**Swift:** 6.0 with strict concurrency checking
**Latest release:** [v1.2.1 — Config Map & nested config support](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/releases/tag/v1.2.1)

---

## What It Does

SwiftLint's power comes with a learning curve: hundreds of rules, a hand-edited YAML config file, and no easy way to preview impact before enabling a rule. SwiftLint Rule Studio solves that by wrapping the CLI in a native SwiftUI application that lets you:

- **Browse rules** — Search and filter the full SwiftLint rule catalog with descriptions, examples, and rationale
- **Simulate impact** — See exactly how many violations a rule would add to your codebase *before* enabling it
- **Edit config safely** — Preview a YAML diff of every change, with automatic backups before any write
- **Inspect violations** — Browse violations grouped by file, rule, or severity, with one-click "Open in Xcode" navigation
- **Manage your workspace** — Persistent workspace bookmarks and incremental background analysis

### Key Features

| Feature | Description |
|---|---|
| Rule Browser | Searchable, filterable catalog of all SwiftLint rules with rich metadata |
| Rule Detail Panel | Full documentation, triggering/non-triggering examples, rationale, related rules, and Swift Evolution links |
| YAML Configuration Engine | Comment-preserving YAML editor with before/after diff preview and atomic writes |
| Impact Simulation | Run a dry-run to see violation counts before enabling any rule |
| Violation Inspector | Filter, group, and bulk-manage violations; export to CSV or JSON |
| Xcode Integration | Open any violation at the exact line in Xcode with a single click |
| Onboarding | Detects your SwiftLint installation and guides you through workspace setup |

---

## What's New in v1.2.1

**Nested `.swiftlint.yml` support and safer config editing.**

- **Config Map** — a new view showing a sparse tree of every nested `.swiftlint.yml` in your project, alongside the effective resolved config for any folder, with per-rule "set by" attribution (which layer turned a rule on/off or set its value).
- **Correct nested-config analysis** — analysis now respects nested configs the way SwiftLint and CI do, instead of forcing the root config. This fixes over-reported violations in folders that relax rules (e.g. a `Tests/.swiftlint.yml` that disables `force_unwrapping`).
- **Config editor fidelity** — editing and saving a config no longer drops `custom_rules` or scalar rule shorthands like `line_length: 120`; those values are now understood and preserved exactly.

See the [full release notes](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/releases/tag/v1.2.1).

---

## Requirements

- **macOS 14.0 (Sonoma)** or later
- **SwiftLint** installed and available on your `$PATH` (see [SwiftLint installation](https://github.com/realm/SwiftLint#installation))
- Xcode 15 or later (to build from source)

SwiftLint Rule Studio calls the SwiftLint CLI under the hood. It works with any SwiftLint version that supports `swiftlint rules --format json`.

---

## Installation

### Build from Source

```bash
git clone https://github.com/Joseph-Cursio/SwiftLintRuleStudio.git
cd SwiftLintRuleStudio
open SwiftLintRuleStudio.xcodeproj
```

Build and run with **⌘R** in Xcode, or from the command line:

```bash
xcodebuild -scheme SwiftLintRuleStudio -configuration Release build
```

---

## Running Tests

```bash
xcodebuild test -scheme SwiftLintRuleStudio -destination 'platform=macOS'
```

The test suite uses the [Swift Testing](https://developer.apple.com/xcode/swift-testing/) framework (500+ tests).

### Specs: what the app does, as examples that run

[SwiftLintRuleStudioCore/Specs](SwiftLintRuleStudioCore/Specs) says what the app does with a `.swiftlint.yml`, as Gherkin scenarios that run as tests, so they can't drift from the code the way prose can. They cover which rules run under a config ([rule_enablement.feature](SwiftLintRuleStudioCore/Specs/Features/rules/rule_enablement.feature)), how the app repairs a file SwiftLint ignores ([only_rules_repair.feature](SwiftLintRuleStudioCore/Specs/Features/rules/only_rules_repair.feature)), what turning a rule on or off does to the file ([toggling_rules.feature](SwiftLintRuleStudioCore/Specs/Features/rules/toggling_rules.feature)), what the app says changes between two configs ([change_summary.feature](SwiftLintRuleStudioCore/Specs/Features/comparison/change_summary.feature)), rules SwiftLint has renamed or removed ([renamed_rules.feature](SwiftLintRuleStudioCore/Specs/Features/migration/renamed_rules.feature)), importing a config ([merging_configs.feature](SwiftLintRuleStudioCore/Specs/Features/importing/merging_configs.feature)), what a save leaves as it was ([keeping_the_file.feature](SwiftLintRuleStudioCore/Specs/Features/saving/keeping_the_file.feature)), nested configs ([nearest_config.feature](SwiftLintRuleStudioCore/Specs/Features/nested/nearest_config.feature)), backups ([backups.feature](SwiftLintRuleStudioCore/Specs/Features/history/backups.feature)), the health score ([health_score.feature](SwiftLintRuleStudioCore/Specs/Features/health/health_score.feature)), Rule Audit's counts ([rule_audit.feature](SwiftLintRuleStudioCore/Specs/Features/auditing/rule_audit.feature)), and the violations of an analysis with the user's marks on them ([marking_violations.feature](SwiftLintRuleStudioCore/Specs/Features/violations/marking_violations.feature)). [Specs/README.md](SwiftLintRuleStudioCore/Specs/README.md) says how to read and run them.

```bash
swift test --package-path SwiftLintRuleStudioCore --filter '^SwiftLintRuleStudioCoreSpecs\.'
```

---

## Project Structure

```
SwiftLintRuleStudio/
├── App/                     # Application entry point
├── Core/
│   ├── Models/              # Rule, Violation, Configuration models
│   ├── Services/            # RuleRegistry, WorkspaceAnalyzer, ViolationStorage, etc.
│   └── Utilities/
└── UI/
    ├── Components/          # Reusable SwiftUI components
    ├── ViewModels/          # MVVM view models
    └── Views/               # Feature views (RuleBrowser, ViolationInspector, etc.)
```

For a full architectural overview, see [CLAUDE.md](CLAUDE.md).

---

## Acknowledgements

### SwiftLint

This application is, at its core, a graphical wrapper around [SwiftLint](https://github.com/realm/SwiftLint) — one of the most valuable tools in the Swift ecosystem. All credit for the linting engine, rule definitions, and rule documentation belongs to the SwiftLint maintainers and contributors. Without SwiftLint, this application would not exist.

- **SwiftLint** — [realm/SwiftLint](https://github.com/realm/SwiftLint) — MIT License
  Created by JP Simard and the Realm team, maintained by the SwiftLint community

### Open Source Dependencies

**Runtime:**

- **[Yams](https://github.com/jpsim/Yams)** (v6.2.1) — A Swift YAML parser and serializer used for reading and writing `.swiftlint.yml` configuration files. MIT License.

**Testing:**

- **[ViewInspector](https://github.com/nalexn/ViewInspector)** (v0.10.3) — Runtime inspection of SwiftUI views in unit tests. MIT License.
- **[SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin)** (v0.1.0) — Runs the specs' Gherkin feature files as Swift Testing tests. MIT License.

---

## License

SwiftLint Rule Studio is released under the MIT License.

```
MIT License

Copyright (c) 2026 SwiftLint Rule Studio Contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

*SwiftLint Rule Studio is not affiliated with or endorsed by the SwiftLint project, Realm, or MongoDB.*
