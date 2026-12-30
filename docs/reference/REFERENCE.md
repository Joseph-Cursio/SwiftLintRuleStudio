# SwiftLint Rule Studio — Feature Reference

This document describes every control, field, and behavior in SwiftLint Rule Studio. It is organized by feature panel, not by workflow. If you are looking for step-by-step walkthroughs, see [USER_GUIDE.md](USER_GUIDE.md).

---

## Table of Contents

1. [Interface Overview](#1-interface-overview)
2. [Rule Browser](#2-rule-browser)
3. [Rule Detail Panel](#3-rule-detail-panel)
4. [Impact Simulation](#4-impact-simulation)
5. [Violation Inspector](#5-violation-inspector)
6. [Configuration Management](#6-configuration-management)
7. [Workspace Management](#7-workspace-management)
8. [Keyboard Shortcuts](#8-keyboard-shortcuts)
9. [Glossary](#9-glossary)

---

## 1. Interface Overview

### Window Layout

The main window uses a two-column `NavigationSplitView`:

| Column | Contents |
|--------|----------|
| **Sidebar** | Navigation links and workspace name |
| **Detail** | The selected panel fills this area |

### Sidebar Navigation Links

| Link | Panel |
|------|-------|
| Rules | Rule Browser |
| Violations | Violation Inspector |
| Dashboard | Rule and violation counts, and the configuration health score |
| Safe Rules | Safe Rules Discovery (batch simulation) |
| Version History | Configuration backup timeline |
| Compare Configs | Side-by-side config comparison |
| Version Check | SwiftLint version compatibility checker |
| Template Library | Ready-made configs to start from |
| Import Config | URL and file config importer |
| Branch Diff | Git branch configuration diff (SwiftLint Rule Studio only) |
| Migration | Migration Assistant |

The workspace name and path are displayed at the top of the sidebar when a workspace is open.

### Split Panel Views

Rule Browser and Violation Inspector are both horizontal split views: a list panel on the left and a detail panel on the right. The left panel has a minimum width of 450 pt and a maximum of 560 pt. The detail panel takes all remaining space.

---

## 2. Rule Browser

### Search

The search field matches against three fields on each rule simultaneously:

| Field | What is matched |
|-------|-----------------|
| Identifier | `force_cast`, `line_length`, etc. |
| Name | Human-readable name (e.g., "Force Cast") |
| Description | Short description text (excluding placeholder "Loading…" text) |

Search is case-insensitive. The field has a clear button (✕) that appears only when text is present.

### Status Filter

The **Status** picker controls which rules are shown based on their configuration state.

| Option | What it shows |
|--------|---------------|
| **All** | Every rule regardless of state |
| **Enabled** | Rules where `isEnabled` is `true` in the loaded config |
| **Disabled** | Rules where `isEnabled` is `false` (includes unconfigured default-off rules) |

### Type Filter

The **Type** picker filters on how SwiftLint treats a rule out of the box, regardless of the loaded config.

| Option | What it shows |
|--------|---------------|
| **All** | Every rule regardless of type |
| **Default** | Rules SwiftLint runs unless a config disables them (`isOptIn == false`) |
| **Opt-In** | Rules SwiftLint runs only when a config adds them to `opt_in_rules` (`isOptIn == true`) |

Status and Type combine. **Disabled** + **Default** lists the default rules the config turns off; **Enabled** + **Opt-In** lists the opt-in rules it turns on. An opt-in rule can be either enabled or disabled.

When the list panel is too narrow for all four pickers (Status, Type, Category, Sort) on one row, they wrap onto two: Status and Type above Category and Sort.

### Category Filter

The **Category** picker filters to a single rule category. Categories include: Style, Idiomatic, Lint, Performance, Metrics, SwiftUI, and others. Each category entry shows a count of how many rules match the current search, status, type and preset filters (i.e., counts respond to active filters).

### Sort Options

The **Sort** picker orders the filtered rule list.

| Option | Sort key |
|--------|----------|
| **Name** | Human-readable name, ascending, locale-sensitive |
| **Identifier** | Rule identifier string, ascending |
| **Category** | Category alphabetically, then by name within each category |

### Clear Filters

The **Clear Filters** toolbar button resets every filter at once: search text, category, status, type, and the active preset. The button is disabled when no filters are active.

### Multi-Select Mode

Multi-select mode is toggled with the **Multi-Select** toolbar button (checklist icon). When active, the button label reads **Exit Multi-Select**.

In multi-select mode:
- The rule list switches to multi-item selection. Clicking a row toggles it in/out of the selection set.
- Standard macOS list selection (click, Shift-click, Command-click) applies.
- The **Bulk Operation Toolbar** appears between the filter bar and the rule list.
- Rule detail is not shown — clicking a row selects it rather than navigating to its detail.

Exiting multi-select clears the selection and hides the Bulk Operation Toolbar.

### Bulk Operation Toolbar

The Bulk Operation Toolbar is visible only when multi-select mode is active. It shows the count of selected rules and provides these actions:

| Action | Effect |
|--------|--------|
| **Enable All** | Marks all selected rules as enabled in a proposed config; opt-in rules are added to `opt_in_rules` and removed from `disabled_rules` |
| **Disable All** | Marks all selected rules as disabled; rules are removed from `opt_in_rules` |
| **Set Severity** | Sets a uniform severity (Warning / Error) for the selected rules that are on. SwiftLint warns about settings for a rule that is off, so those are skipped, and the preview names them. So are rules whose settings a `child_config` has, since SwiftLint reads that file last. The options a `parent_config` gives a rule are written with its severity, because SwiftLint takes a rule's settings from one file |
| **Clear** | Deselects all rules without exiting multi-select mode |

**Enable All**, **Disable All** and **Set Severity** each open the [YAML Diff Preview](#yaml-diff-preview) with the combined change for all selected rules, before writing anything to disk. Changes are saved as a single atomic write.

### Rule Preset Picker

A **Presets** toolbar menu applies curated rule sets as a filter. Selecting a preset clears the other filters and shows only the preset's rules; the other filters can then narrow it further (for example, **Type: Opt-In** within a preset), and the list follows the **Sort** picker. The preset stays on until it's turned off. Presets do not modify the config; they only change which rules are visible in the list.

While a preset is on, the Presets toolbar icon is filled, its tooltip names the preset, and the menu shows a checkmark next to it. Turn it off by choosing **Turn Off "<name>"** at the top of the menu, by choosing the checked preset again, or with **Clear Filters**.

---

## 3. Rule Detail Panel

### Header

The header shows the rule's human-readable name, its identifier beneath it, and a category badge in the top-right corner. Below the name, status badges are shown when applicable:

| Badge | Condition | Color |
|-------|-----------|-------|
| **Enabled** | Rule is active in the loaded config | Green |
| **Opt-In Rule** | `isOptIn == true` | Secondary (gray) |
| **Auto-correctable** | `supportsAutocorrection == true` | Blue |
| **Swift X.X+** | A minimum Swift version is set | Secondary (gray) |

Badges are omitted if their condition is false.

### Description Section

Shows the SwiftLint rule description and, when available, the full markdown documentation rendered as styled text. If the short description text already appears in the markdown, the short description is suppressed to avoid duplication. A "Source: SwiftLint documentation" link appears below the rendered content and opens the official SwiftLint docs page for that rule.

### Why This Matters Section

Displays a rationale paragraph extracted from the markdown documentation. Shows "No rationale available" if the markdown does not contain a recognizable rationale section.

### Configuration Section

| Control | Description |
|---------|-------------|
| **Enable this rule** toggle | Enables or disables the rule in the pending config changes. Toggle state reflects the current saved configuration. |
| **Severity** picker | Visible when the rule is enabled. Segmented control with Warning / Error / Hint options. |
| **Parameters** | Visible when the rule is enabled and exposes configurable parameters. Each parameter is shown as a labeled field with its type and default value. A rule with a **warning** and an **error** level has a checkbox beside **error**: without an error level, every violation is a warning. SwiftLint reads a file that sets **warning** alone that way, so the app writes both when the rule has both. A list takes new entries of the kind it has: numbers, texts, or several items that share a place, with commas between them. Ranges, and the modules in **allowed_transitive_imports**, can be removed, and are added in the file. |
| **Settings from another file** | Visible when the rule is enabled and its settings come from a file pulled in with `parent_config` or `child_config`, which it names. SwiftLint takes all of a rule's settings from the last file that has any: the `parent_config` first, then `.swiftlint.yml`, then the `child_config`. So when you change a setting a `parent_config` has, a save writes them all to `.swiftlint.yml`, and even the defaults if you put every one back. A change to settings a `child_config` has is refused, since it would do nothing. |
| **"You have unsaved changes"** warning | Appears whenever `pendingChanges` is non-nil — i.e., any toggle, severity, or parameter change that has not yet been saved. The changes are kept when you select another rule or screen, and the rule list marks the rule "Unsaved changes". Opening another workspace and quitting ask whether to save them. |
| **Simulate Impact** button | Available when a workspace is open. Runs a background SwiftLint simulation and opens the Impact Simulation sheet. |

**Discard** and **Save…**, beside that warning, are enabled only when pending changes exist:

| Button | Action |
|--------|--------|
| **Discard** | Puts the rule back to what the file has. |
| **Save…** (⌘S) | Opens the [YAML Diff Preview](#yaml-diff-preview). Its **Save Changes** button writes the change to `.swiftlint.yml` and [runs SwiftLint again](#re-analysis-triggers). **Cancel** keeps the change in the pane, unsaved. |

After a successful save, a "Configuration Saved" alert confirms the write. The alert states that the changes were written to the workspace's `.swiftlint.yml` file. A timestamped backup of the previous config is automatically created before the write.

### Current Violations Count

Shows how many open violations the rule has in the workspace, neither suppressed nor resolved, loaded from `ViolationStorage`. Displays a spinner while counting. A count of zero is shown in green; any positive count is shown in orange. While SwiftLint runs, or after an analysis that failed, the count is from before: it is gray, and a note says so. A workspace without a finished analysis has no count.

### Related Rules

Lists up to five rules from the same category. Shows "+ N more" if more than five exist.

### Swift Evolution Section

Lists any Swift Evolution proposal URLs linked in the rule's markdown documentation.

---

## 4. Impact Simulation

### Single-Rule Simulation

The Impact Simulation sheet is opened from the Rule Detail panel's **Simulate Impact** button. It shows results for one rule at a time.

| Field | Description |
|-------|-------------|
| **Rule name and identifier** | Header identifying which rule was simulated |
| **Safe / Has violations** indicator | Green checkmark circle if `violationCount == 0`; orange warning triangle otherwise |
| **Violations** | Total count of violations that would be introduced |
| **Affected Files** | Count of unique files that contain at least one violation |
| **Simulation Time** | Wall-clock duration of the SwiftLint run, in seconds (two decimal places) |

When violations exist, up to 20 are listed with file path, line number, message, and severity icon. If there are more than 20, a "… and X more violations" note is shown.

When `isSafe` is true (zero violations), an **Enable Rule** button appears in the toolbar. Clicking it turns the rule on in Rule Detail and closes the sheet. Nothing is written until you save it there, with **Save…**.

### Safe Rules Discovery

Safe Rules Discovery (the **Safe Rules** sidebar link) simulates every disabled rule in sequence and collects those with zero violations.

| State | Description |
|-------|-------------|
| **Empty / not started** | Empty state with a "Start Discovery" prompt |
| **Discovering** | Progress view showing current rule index, total rules, and the rule ID being tested |
| **Results list** | Each discovered safe rule is shown as a row with a toggle checkbox and a "Zero violations • Safe to enable" label |

In **Rule Audit**, **Enable All Safe Rules** turns on every safe rule at once, and **Enable** beside a rule turns on that one. To turn on several others together, safe or not, check them and click **Enable Selected**, which shows at the bottom right while any are checked. All three open the [YAML Diff Preview](#yaml-diff-preview) first.

---

## 5. Violation Inspector

### Statistics Bar

Three count badges are always visible above the violation list:

| Badge | Value |
|-------|-------|
| **Total** | Count of violations matching current filters |
| **Errors** | Count of `.error` severity violations in the filtered set |
| **Warnings** | Count of `.warning` severity violations in the filtered set |

These count suppressed and resolved violations too, since the list has them. The number on the app's Dock icon and the notification after an analysis count only open ones, as the Dashboard does.

### Warning Threshold Banner

When the workspace has as many warnings as the configuration's `warning_threshold`, or more, `swiftlint lint` reports an extra error and fails. A red banner below the badges then shows SwiftLint's message. The error belongs to no file or rule, so it isn't in the list, the badges or an export. The banner reflects the last analysis, whatever the filters.

### Search

The search field matches violations against:
- File path (substring, case-insensitive)
- Rule identifier (substring, case-insensitive)
- Violation message (substring, case-insensitive)

### Filter Controls

All filter controls are in a horizontal scrollable bar. Multiple filters compose with AND logic (a violation must satisfy all active filters).

| Control | Description |
|---------|-------------|
| **Rule** menu | Multi-select dropdown. Only rule IDs present in the current violation set are listed. Multiple IDs can be active simultaneously. |
| **Severity** menu | Multi-select dropdown. Options: Error, Warning. |
| **Group** menu | Sets the grouping mode (see Grouping below). |
| **Sort** menu | Sets the sort key (see Sorting below). |
| **Clear** button | Appears when any filter is active. Resets search text, selected rule IDs, and selected severities simultaneously. |

Note: `selectedFiles` and `showSuppressedOnly` are available as ViewModel properties for programmatic use, but are not exposed as controls in the current filter bar UI.

### Grouping Options

| Option | Behavior |
|--------|----------|
| **None** | Flat list, no section headers |
| **File** | Grouped by `filePath`, sections sorted alphabetically |
| **Rule** | Grouped by `ruleID`, sections sorted alphabetically |
| **Severity** | Grouped by severity; Error sections appear before Warning |

### Sort Options

| Option | Sort key |
|--------|----------|
| **File** | `filePath` |
| **Rule** | `ruleID` |
| **Severity** | Severity level |
| **Date** | `detectedAt` timestamp |
| **Line** | Line number |

Sort direction can be **Ascending** or **Descending**.

### Violation Detail Panel

Selecting a violation opens its detail in the right panel.

| Section | Fields |
|---------|--------|
| **Header** | Severity badge; "Suppressed" label (if `suppressed == true`); "Resolved" label with green checkmark (if `resolvedAt != nil`) |
| **Rule** | `ruleID` as a title |
| **Location** | File path, line number, column (optional) |
| **Message** | Full violation message text |
| **Actions** | Suppress button, or Unsuppress if the violation is suppressed (SwiftLint Rule Studio only); Mark as Resolved button, or Reopen if it is resolved |

### Suppress Action

Clicking **Suppress** opens a dialog with an optional "Suppression Reason" text field (3–6 lines). If no reason is entered, the default reason "Suppressed via Violation Inspector" is used.

The violation is marked as suppressed in the app's own database, with the reason. The source isn't changed, so SwiftLint still reports the violation outside the app. Suppressed violations remain in the list, and in its totals, with a "Suppressed" badge; the Dashboard and Rule Detail don't count them. A later analysis keeps the mark: see [How Long a Mark Lasts](#how-long-a-mark-lasts).

To suppress multiple violations at once, select them in the list and use **Actions → Suppress Selected** (⌘⇧S).

**Unsuppress** in the detail panel takes the mark off the violation shown there, and the reason with it. For several violations, use **Actions → Unsuppress Selected**, which is in the menu when a selected violation is suppressed.

Suppress is in SwiftLint Rule Studio only; Rule Explorer for SwiftLint, the App Store edition, leaves out the buttons, the menu items and the Suppressed count.

### Mark as Resolved

To mark violations as resolved, use the button in the detail panel, or **Actions → Mark as Resolved** (⌘⇧R) from the toolbar when violations are selected. A violation that SwiftLint still reports stays resolved until you click **Reopen**, or use **Actions → Reopen** for several.

### How Long a Mark Lasts

A suppressed or resolved violation keeps its mark for as long as SwiftLint reports the same rule in the same line of code of the same file. The line can move, and its indentation and the numbers in SwiftLint's message can change. An edit to the line itself, or a new name for the file, makes it a new violation. If a file has several equal lines with violations of the rule, the app goes by how the lines before and after your edit moved. If it is still unclear which line is which, for example because you deleted one of them, they can count as new.

The app keeps a hash of the line for this, not its text. If it can't read the file, or you saved the file while SwiftLint was linting, the line number and the message have to be the same instead.

### Open in Xcode

The **Open in Xcode** button in the violation detail panel opens the file at the violation's line. The integration tries the following methods in order:

1. `/usr/bin/xed --line <N> <path>` — preferred, most reliable
2. `xcode://file?path=<path>&line=<N>&column=<N>` URL scheme — fallback
3. Opening the file in the default registered application — last resort

If none succeed, an "Error Opening File" alert is shown. Error cases include: file not found, invalid path, Xcode not installed, and general failure.

### Export

The **Export** toolbar menu provides four options:

| Option | Scope | Format |
|--------|-------|--------|
| Export Filtered as JSON | All violations in the current filtered view | JSON |
| Export Filtered as CSV | All violations in the current filtered view | CSV |
| Export Selected as JSON | Only the selected violations | JSON |
| Export Selected as CSV | Only the selected violations | CSV |

"Export Selected" options are disabled when no violations are selected.

**JSON format:** Pretty-printed with sorted keys. Dates are ISO 8601. The output is a JSON array of violation objects.

**CSV format:** 10 columns: Rule ID, File Path, Line, Column, Severity, Message, Detected At (ISO 8601), Resolved At (ISO 8601 or empty), Suppressed (true/false), Suppression Reason. String fields containing commas or quotes are RFC 4180 quoted.

**File naming:** `violations_{scope}_{YYYYMMDD_HHmmss}.{json|csv}`

---

## 6. Configuration Management

### YAML Diff Preview

The YAML Diff Preview sheet appears before the app changes a `.swiftlint.yml`, with two exceptions:

- **Create Default Configuration** writes the file at once. It is offered only when the workspace has none, so there is nothing to lose.
- **Save**, when the app asks about unsaved changes as you open another workspace or quit, saves them without a preview.

If the file was edited in another app while the preview was open, saving writes nothing yet: the preview shows the change to the file as it is now, to review again.

The sheet has two tabs. It opens on **Full Diff** from Rule Detail, Rule Audit, Version Check, Version History and **Review Fix…**:

| Tab | Content |
|-----|---------|
| **Summary** | What SwiftLint will check differently: **Rules turned on**, **Rules turned off**, **Settings changed** (one line per setting, e.g. `warning: 160 → 120`), **Paths** (newly excluded or included, or no longer), and **Other changes** (`only_rules`, the reporter, and settings such as `custom_rules` or `warning_threshold`). Rules switched on or off through `opt_in_rules`, `disabled_rules`, `analyzer_rules` or `only_rules` count, not just per-rule settings blocks, following SwiftLint's precedence (`disabled_rules` wins over `opt_in_rules`) and treating renamed rules as the same rule. When nothing SwiftLint checks changes, it says whether the two versions are identical or only their text differs. |
| **Full Diff** | The file as it is, and as the save will write it, comments and layout included |

**Copy for PR** copies the same summary as Markdown. Where GitHub would change how a path or setting reads, such as the stars in `Sources/**/Generated`, that line's values are in code. SwiftLint's own rules link to their documentation; custom rules have no page there. The sheet has a **Save Changes** button (⌘↩), called **Restore** for a restore, and a **Cancel** button (Esc). Cancelling leaves the config unchanged.

**How the file is written:** a save edits `.swiftlint.yml` rather than rewriting it. Every top-level section the change doesn't touch is kept exactly as written, comments and blank lines included; a changed list gains or loses only the affected items (comments between items stay); a changed rule-settings block has only the changed settings rewritten, in place. A comment at the end of a line stays when the line's value changes, so check that it still holds. A comment directly above a list item or a setting goes when that item or setting does. New sections go at the end. A block that can't be edited in place, such as a rule's settings with a list in them, is written out again without the comments inside it, and if no edit can be made safely, the whole file is. Full Diff shows which comments go.

### Version History

**Where backups are kept:**

Backups are kept in the app's own folder, not in your project: `~/Library/Application Support/SwiftLintRuleStudio/Config Backups/`, one subfolder per configuration file, named after the project folder plus a short hash of the configuration's path (the sandboxed Explorer edition keeps its own copy of this folder inside its container). Each subfolder holds a `config-path.txt` naming the file it belongs to. **Show in Finder** in the toolbar opens it. A project that moves starts a new history.

The filename pattern is:

```
{configFileName}.{unixTimestamp}.backup
```

Example: `.swiftlint.yml.1703467200.backup`

The timestamp is a Unix epoch integer (seconds since 1970-01-01 UTC), always ten digits. Backups are listed newest-first.

A backup is taken before every save, except when the file hasn't changed since the newest backup. Two backups in the same second never overwrite each other: the later one takes the next second. After each successful save the app keeps 50 backups of that configuration in all: the oldest one (the file as it was before the app first changed it) plus the 49 newest. Over that limit, a backup whose contents a newer one repeats — a restore's safety copy, often — is removed first. The oldest stays even when a newer one repeats it, as happens once you restore it and make another change.

**Backups in the project folder:**

Earlier versions wrote backups beside `.swiftlint.yml`. Version History still lists them, and shows how many there are with a **Move Out of Project** button, which copies them into an `Earlier` subfolder of the app's folder and sends the originals to the Trash. A backup that can't go to the Trash is left in the project. Nothing moves or deletes them automatically, and automatic pruning never touches them, before or after a move.

**Backup list columns:**

| Column | Description |
|--------|-------------|
| Date / Time | Formatted date and time of the backup |
| File size | Human-readable byte count |

**Compare two backups:**

The list starts with **Current**, the `.swiftlint.yml` as it is now, followed by the backups. Click one version, then a second. Version **①** (blue) is "before" and **②** (green) is "after": the older of two backups goes first, and **Current** always goes first, so the comparison shows what restoring the backup would change. The panel on the right shows the change from ① to ② with the same **Summary** and **Full Diff** tabs as the YAML Diff Preview. The summary reads the files that `parent_config` and `child_config` pull in as they are now, since the history keeps only this file.

Click the **→** arrow between the two dates to swap before and after. The restore button always brings back the "after" version, and says which: **Restore Older Version** or **Restore Newer Version**. It is hidden when **Current** is the "after" version, since there is nothing to restore. **Clear Comparison**, or **Clear** above the list, deselects both.

**Restore:**

Right-click any backup row (not **Current**) → **Restore This Version**. The [YAML Diff Preview](#yaml-diff-preview) shows what that changes in the current file, and **Restore** in it does it. If either version can't be read as a configuration, only the text is compared. Before restoring, the service automatically creates a safety backup of the current config in the app's backup folder (with the current Unix timestamp). The restore is a full content replacement.

**Prune toolbar menu:**

| Option | Keeps |
|--------|-------|
| Keep Last 5 | 5 most recent backups |
| Keep Last 10 | 10 most recent backups |
| Keep Last 20 | 20 most recent backups |

Older backups are deleted from disk, including any still in the project folder. The Refresh button (↺) reloads the list from disk.

### Dashboard

The **Dashboard** sidebar link summarizes the open workspace:

| Tile | What it shows |
|------|---------------|
| **Rules enabled** | Rules the workspace's `.swiftlint.yml` runs, out of all rules, e.g. "120 of 253" |
| **Opt-in rules enabled** | How many opt-in rules the configuration turns on |
| **Errors** / **Warnings** | Open violations from the last analysis: neither suppressed nor resolved. Shown in red / orange when above zero, and as "—" until the workspace's first analysis finishes. While SwiftLint runs, or after an analysis that failed, they are from before: they are gray, and a note below the score says so. |

Below the tiles is the [Configuration Health Score](#configuration-health-score) for the workspace's `.swiftlint.yml`, with its breakdown and recommendations. If the workspace has no `.swiftlint.yml`, the score reflects SwiftLint's defaults and the Dashboard says so. If `.swiftlint.yml` can't be read, the rule tiles show "—" and the Dashboard says why. It recalculates when the workspace changes, when a rule is enabled or disabled, when the workspace gains or loses its `.swiftlint.yml`, when you come back to the app from another one, when an analysis finishes, and from its **Refresh** toolbar button.

### Configuration Health Score

The Health Score is an integer 0–100 with a letter grade. It is calculated as a weighted sum of five sub-scores:

| Sub-score | Weight | What it measures |
|-----------|--------|-----------------|
| **Rules Coverage** | 40% | Proportion of rules enabled relative to the total rule set. Optimal target is ~50% of all rules enabled — below or above this moves the score down. |
| **Category Balance** | 20% | Fraction of rule categories that have at least one enabled rule. Higher coverage across categories is better. |
| **Opt-In Adoption** | 15% | Fraction of a curated set of recommended opt-in rules that are enabled. Curated list includes: `explicit_init`, `first_where`, `joined_default_parameter`, `redundant_nil_coalescing`, `sorted_first_last`, `contains_over_first_not_nil`, `empty_count`, `empty_string`, `flatmap_over_map_reduce`, `last_where`, `modifier_order`, `reduce_into`. |
| **No Deprecated Rules** | 10% | Penalizes use of rules on the deprecated list. 100 if no deprecated rules are in use. |
| **Path Configuration** | 15% | Rewards having `excluded` paths configured (base 50 → +25), especially common patterns like `Pods`, `Carthage`, `vendor`, `build`, `.build` (+15); and having `included` paths (+10). Maximum 100. |

**Grade thresholds:**

| Score | Grade | Display Name | Color |
|-------|-------|--------------|-------|
| 90–100 | A | Excellent | Green |
| 75–89 | B | Good | Blue |
| 60–74 | C | Fair | Yellow |
| 40–59 | D | Needs Work | Orange |
| 0–39 | F | Poor | Red |

**Recommendations** are generated with High / Medium / Low priority and may include a **Review Preset Rules** button when a preset ID is associated with the recommendation. It opens the Rule Browser with that preset active, where the rules can be enabled; it doesn't change the configuration itself. "Enable Recommended Opt-In Rules" names up to three rules from the curated list that aren't enabled, in alphabetical order.

### Import Configuration

The Import Config panel accepts a URL to a remote `.swiftlint.yml` file.

**Import modes:**

| Mode | Behavior |
|------|----------|
| **Replace** | The imported config completely replaces the current `.swiftlint.yml`. A backup is created before writing. |
| **Merge** | Rules from the imported config are merged into the existing config. Imported rules override conflicts on a per-rule basis, and a rule's deprecated name counts as the rule. `disabled_rules`, `opt_in_rules`, and `excluded` paths are unioned (combined). Custom rules join the file's own, and one with the same name replaces it. SwiftLint's other options, such as `strict` or `warning_threshold`, come from the import when it sets them. |

A preview is shown before applying, including validation errors (e.g., if the fetched YAML is empty or contains no rule definitions) and a count of what the chosen mode would change in the current config, when one exists. There is no count when the app would refuse the import: in both modes if SwiftLint rejects the imported config, and for Merge if it rejects the current one. A warning says why.

Merge leaves out `baseline`, `write_baseline`, and a `parent_config` or `child_config` that isn't a URL, because the file they name isn't imported with them. The preview lists any it leaves out. It also lists rules whose settings SwiftLint can't read, such as `force_cast: false`: importing those changes nothing.

### Git Branch Diff

The Git Branch Diff panel compares the current workspace's `.swiftlint.yml` against the same file on any local branch or tag. It is in SwiftLint Rule Studio only; Rule Explorer for SwiftLint, the App Store edition, leaves it out of the sidebar and the title menu.

**Prerequisites:** The workspace must be inside a git repository. If it is not, an error "The workspace is not a git repository" is shown.

**Available refs:** The panel lists all local branches and all tags. The current branch is identified separately; with a tag or a single commit checked out, the panel says that no branch is.

**Comparison:** Reads the `.swiftlint.yml` in the workspace's folder on the selected ref, without checking it out, and compares it with the current file the way [Compare Configs](#compare-configs) does, with Current and the branch name in place of Left and Right. The files a `parent_config` or `child_config` names are read from the ref too, and links are followed. A file git doesn't track, or one outside the repository, is read from disk for both sides. If the config file does not exist on the selected ref, an error is shown. Choosing another ref clears the last comparison.

### Template Library

The Template Library provides curated `.swiftlint.yml` starting points.

**Filter dimensions:**

| Dimension | Options |
|-----------|---------|
| **Project Type** | iOS App, macOS App, Swift Package |
| **Coding Style** | Strict, Balanced, Lenient |

**Coding styles:**

| Style | Character |
|-------|-----------|
| **Strict** | Maximum rules enabled; enforces strong conventions |
| **Balanced** | Moderate rule set; suits most teams |
| **Lenient** | Minimal rules; suitable for legacy codebases or gradual adoption |

The search field looks in the names and descriptions. Each template has a YAML preview that can be toggled.

**Apply This Template…** opens the standard diff-then-save flow. The template replaces the whole `.swiftlint.yml`, with a backup in Version History first, or becomes the file of a project that has none.

### Migration Assistant

The Migration Assistant detects configuration changes needed when upgrading between SwiftLint versions.

**Step types:**

| Step | Auto-apply | Description |
|------|-----------|-------------|
| Rename Rule | Yes | A rule was renamed; updates all config lists and the rules dict |
| Remove Deprecated Rule | Yes | The installed version no longer has the rule, however long ago it was removed; deletes it from all config lists, unless that would leave `only_rules` empty |
| Update Parameter | Yes | A parameter was renamed on a specific rule |
| Manual Action | No | Left to you: new rules to consider, a rule that still works but is deprecated with no replacement, or an `only_rules` that names only removed rules and needs others first |

Auto-applicable steps can be applied in bulk. Manual steps are flagged for human review.

### Compare Configs

The Compare Configs panel compares two configurations, typically from two projects. The left side starts as the open workspace's `.swiftlint.yml`. **Browse…** accepts either a project folder, whose `.swiftlint.yml` is used, or the YAML file itself; hidden files are shown so `.swiftlint.yml` can be picked directly.

The comparison is by what SwiftLint does with each config, counting `opt_in_rules`, `disabled_rules`, `analyzer_rules` and `only_rules`, not just per-rule settings blocks. What a `parent_config` or `child_config` sets counts as well, the way SwiftLint merges it:

| Section | Content |
|---------|---------|
| **Runs only with Left / Right** | Rules SwiftLint runs with one config but not the other, including the rules `only_rules` or `all` switch on or off without naming them |
| **Set Differently** | Rules treated alike by both but with different settings, one line per setting, naming the project that has each value |
| **Paths** | Excluded or included paths that differ; a config with `included` lints only those paths, one without lints every path |
| **Other Settings** | `only_rules`, `all`, the reporter and settings such as `custom_rules`, read Left → Right |
| **Full YAML Diff** | Both files as written |

Each side is named after the folder its file is in. When both folders have the same name, the sides are told apart by file name, or else by the folders above them.

A rule's old name counts as the rule (`variable_name` is `identifier_name`), but a rule that another rule replaced and that still runs, such as `multiple_closures_with_trailing_closure`, is compared as a rule of its own. A rule's levels written as a list, `type_body_length: [300, 400]`, are the same as the block `warning: 300, error: 400`, and a severity on its own, `force_cast: error`, is the same as the block `severity: error`.

Branch Diff uses the same comparison between the current config and another git branch or tag.

---

## 7. Workspace Management

### Valid Workspace Criteria

A directory is accepted as a workspace if it satisfies at least one of the following:

| Criterion | Indicator |
|-----------|-----------|
| Contains `.swift` source files | Any `.swift` file anywhere in the directory tree |
| Contains an Xcode project | A `.xcodeproj` bundle in the directory |
| Contains an Xcode workspace | A `.xcworkspace` bundle in the directory |
| Contains a Swift package | A `Package.swift` file in the directory |

If none of these are present, a `notASwiftProject` error is shown with a descriptive message.

### Recent Workspaces

- The app stores up to **10** recent workspaces in `UserDefaults`.
- Re-opening a workspace that is already in the recent list moves it to the top and updates its `lastOpened` timestamp.
- A workspace that is no longer in the list keeps its violations, and which of them are suppressed or resolved, for when it is opened again. This goes for removing it and for **Clear** too.
- Recent workspaces are listed in the Workspace Selection screen after onboarding.

### Re-Analysis Triggers

SwiftLint runs in the background, whichever section is on screen, after:

- Opening a workspace
- Saving a rule configuration change (single rule or bulk)
- Restoring a config version from Version History
- Importing a config via the Import panel
- Applying a template or a migration
- Creating a default `.swiftlint.yml`

Opening **Violations** runs it too, and so does its Refresh button. If SwiftLint is already running, opening Violations waits for that run. It starts over if the workspace's `.swiftlint.yml`, or a local file that one pulls in, has changed since the run started. It doesn't notice a change to your code, or to the `.swiftlint.yml` of a folder further down: for those, press Refresh, which always starts over.

Changes to the code don't run SwiftLint, and neither do [changes to `.swiftlint.yml` in another app](#editing-swiftlintyml-in-another-app).

Results are stored in `ViolationStorage` (a SQLite-backed actor). Violations, Rule Detail, the Dashboard, Export Report and the number on the Dock icon then show them. Until SwiftLint finishes, Rule Detail, the Dashboard and Export Report say that what they show is from before. The notification after an analysis comes only for one that Violations started or waited for.

### Violations Database Problems

Violations, and the marks you put on them, are kept in `~/Library/Application Support/SwiftLintRuleStudio/violations.db`, inside the container for the sandboxed Explorer edition. If the app can't open or update that file at launch, because it is damaged, read-only or locked, a warning above every section gives the reason. The app then keeps violations in memory: marks from before don't show, and new ones are lost when you quit. It leaves the file as it is.

If the file is only locked or read-only, fix that and reopen the app. If it is damaged, quit the app, move the file to another folder and reopen. That starts a new database, without the marks in the old one.

Some problems show only when the file is used. Then **Violations** gives the reason:

- If the stored violations can't be read, it says so in place of the list, rather than **No Violations**.
- If an analysis fails, or its results can't be stored, a banner above the violations of an earlier one says so. Without any to show, that too is said in place of the list.
- If a mark can't be saved, an alert says so, and the violation stays as it was.

**Export Report** gives the reason too, in place of the number of violations, when it can't read them. For a workspace that hasn't been analyzed yet, it says that instead of 0. While SwiftLint runs, or after an analysis that failed, it says that the violations are from before.

### Missing Config File

If the current workspace has no `.swiftlint.yml`, a `ConfigRecommendationView` banner is shown at the top of the detail area. It offers to create a default config file.

### Custom Rules Named Like SwiftLint's

If a rule under `custom_rules` has the name of one of SwiftLint's own rules, such as `force_cast`, SwiftLint says nothing. It reports both rules under that name, and that name in `disabled_rules` turns off both. The app shows a warning above every section that names the rule. Rename the custom rule to keep the two apart, or click **Dismiss** if the name is meant: the warning doesn't come back for that name in that workspace.

It covers the workspace's own `.swiftlint.yml` and the configs it pulls in with `parent_config` and `child_config`. The **Config Map** has a warning of its own for whichever folder is selected, which can't be dismissed.

### Remote Configs

SwiftLint fetches a `parent_config` or `child_config` that is a web address each time it lints, and keeps a copy in the workspace, which is what the app reads. So the app reads the configuration again when an analysis finishes. Until SwiftLint has first fetched the file, the app doesn't know what it sets.

When SwiftLint can't fetch the file, or can't save it in the workspace, and has no copy from before, it ignores the whole `.swiftlint.yml`. After such an analysis, a warning above every section but the **Config Map** says so and names the address. The Config Map says it in its own notice. The warning goes away once an analysis has fetched the file, or when the address changes.

The sandboxed Explorer edition has no network access, so it can't fetch one. It goes by the copy that `swiftlint` left in the workspace when it was last run outside the app.

### Editing .swiftlint.yml in Another App

When you come back to the app, it reads `.swiftlint.yml` again. The rule list, the open rule, the Dashboard, the Config Map and the banners about a missing file or its rule lists then show what the file says. Changes to a rule that you haven't saved are kept on top of it. Coming back doesn't analyze the violations again: open **Violations**, or press Refresh if it is already on screen. If the workspace has gained a `.swiftlint.yml` with Violations on screen, it is analyzed right away.

---

## 8. Keyboard Shortcuts

| Shortcut | Context | Action |
|----------|---------|--------|
| ⌘O | Global | Open Workspace (File → Open Workspace…) |
| ⌘A | Violation Inspector | Select all violations in the current filtered view |
| ⌘⇧A | Violation Inspector | Clear selection |
| ⌘→ | Violation Inspector | Select next violation |
| ⌘← | Violation Inspector | Select previous violation |
| ⌘⇧S | Violation Inspector (selection active) | Suppress selected violations (SwiftLint Rule Studio only) |
| ⌘⇧R | Violation Inspector (selection active) | Mark selected violations as resolved |

---

## 9. Glossary

| Term | Definition |
|------|------------|
| **Auto-correctable** | A rule for which SwiftLint can automatically fix violations using `swiftlint --fix`. Marked with a wand badge in the Rule Detail header. |
| **Config** | Short for `.swiftlint.yml`, the YAML configuration file that controls which rules are active and how they are parameterized. |
| **Disabled Rule** | A rule that is not currently producing violations. This includes rules explicitly listed under `disabled_rules` and opt-in rules that have not been added to `opt_in_rules`. |
| **Enabled Rule** | A rule that is currently active and will be checked during a SwiftLint run. Default-on rules are enabled unless explicitly disabled; opt-in rules are enabled only when listed under `opt_in_rules`. |
| **Health Score** | A 0–100 integer measuring the quality of the workspace `.swiftlint.yml` on five dimensions (coverage, balance, opt-in adoption, deprecation, path config). See [Configuration Health Score](#configuration-health-score). |
| **Opt-In Rule** | A SwiftLint rule that is **off by default** across all projects. It must be explicitly enabled by adding its identifier to `opt_in_rules` in the config. Opt-in rules are marked with a neutral "Opt-In Rule" badge in the detail panel and an "Opt-In" tag in the rule list. |
| **Severity** | The level at which a violation is reported. Options: `warning` (non-blocking, shown in orange), `error` (blocking, shown in red), `hint` (informational). The default severity for most rules is `warning`. |
| **Simulation** | A dry-run of SwiftLint using a temporary config that includes a rule not currently in the workspace config. The result shows how many violations the rule would produce without actually modifying the config. |
| **Suppressed Violation** | A violation marked as intentional, with a reason, in the app's own database. The source isn't changed, so SwiftLint still reports it outside the app. The Dashboard and Rule Detail don't count it. |
| **Violation** | A specific location in source code where a SwiftLint rule was triggered. Identified by rule ID, file path, line, column, severity, and message. |
| **Workspace** | A directory containing a Swift project (identified by the presence of `.swift` files, `.xcodeproj`, `.xcworkspace`, or `Package.swift`). The app operates on one workspace at a time. |
