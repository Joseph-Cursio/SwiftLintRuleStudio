# Changelog

All notable changes to SwiftLint Rule Studio are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

---

## [Unreleased]

---

## [1.3.0] — 2026-12-30

The first release with an app to download. Saving a `.swiftlint.yml` changes only what you changed, and shows it first. **Run Rule Audit again if you used it in 1.2.1:** it reported 0 violations for rules that were off, so they looked safe to turn on.

### Added
- The Dashboard shows how many rules are on, and the open errors and warnings. It was an empty page
- A health score for the configuration on the Dashboard, with the five parts it is made of, and recommendations
- A **Type** filter in the Rules list (All, Default, Opt-In), which combines with **Status**. Opt-In was a status before
- The change preview's Summary tab lists the rules a change turns on and off, and the settings and paths it changes, as SwiftLint will apply them. It listed only rules' own settings
- Version History has the present file at the top, as **Current**, to compare with any backup, and can swap the two sides
- Rules that only `swiftlint analyze` runs are tagged "Not checked in this app"
- The licence of Yams, the open-source package in the app, is in the About panel
- A warning above every section when a custom rule has the name of one of SwiftLint's own rules. SwiftLint says nothing about it, reports both under that name, and turns off both when `disabled_rules` has it. The warning covers the open workspace's `.swiftlint.yml` and the configs it pulls in, and can be dismissed. The Config Map keeps its own
- **Enable Selected** in Rule Audit turns on the rules you checked, in one previewed save. The checkboxes were there, but nothing used them. VoiceOver now says which rules are checked
- A suppressed or resolved violation can be opened again (#283), with **Unsuppress** and **Reopen** in its details, and in the Actions menu for several at once

### Changed
- The app needs macOS 14 or later. Version 1.2.1 was built for macOS 26.2 and later, though its README said 13
- A save changes only the sections of `.swiftlint.yml` that the change is in, and leaves the comments, blank lines and layout of the rest. It wrote the whole file out again, and kept only comments above a top-level key. It still does so for a few files it can't edit in place
- A preset in the Rules list stays on while you filter or sort, and can be turned off
- Compare Configs and Branch Diff compare the rules that run, the paths and the other settings. They listed only differences in rules' own settings
- Rule Detail, Rule Audit, Version Check and **Restore This Version** show what will change in `.swiftlint.yml` before they write it, as the guides said (#388). **Save…** and ⌘S in Rule Detail open the preview, and **Fix All Renames** is one preview and one save. **Create Default Configuration** still writes at once, since it's offered only when there is no file to lose
- Full Diff shows the file itself and the text a save will write. It showed both written out anew, so it couldn't show a comment that was about to go
- A comment at the end of a line stays when a save changes the line's value, such as the one in `warning: 120 # agreed with the team` (#149). A comment directly above a setting goes when the setting does, as it did above a rule taken out of a list
- The bulk toolbar no longer has **Preview Changes**, which did nothing (#388). Each bulk action opens its own preview
- SwiftLint runs when a workspace is opened, not only once you open Violations (#390)
- Rule Detail, the number on the Dock icon and the notification after an analysis count only open violations, as the Dashboard does (#283). Rule Detail counted resolved ones, and the other two counted suppressed ones too
- Configuration backups are kept in the app's own folder (`~/Library/Application Support/SwiftLintRuleStudio/Config Backups/`, inside the container for the sandboxed Explorer edition) instead of beside `.swiftlint.yml`, where each save left an untracked `.swiftlint.yml.<timestamp>.backup` in the project. Each configuration keeps 50 backups in all: the oldest, even after it has been restored (#154), plus the 49 newest. Version History still lists backups an earlier version left in the project folder, and offers to move them out (the originals go to the Trash, and the moved copies are never pruned automatically); nothing moves them automatically.
- No backup is taken when the file hasn't changed since the newest backup, two backups in the same second no longer overwrite each other, and a backup holds the configuration's bytes even when `.swiftlint.yml` is a symlink.
- Simulation copies of a workspace are now kept in `~/Library/Caches` (the app's caches folder) rather than the temp folder, except for workspaces under `/tmp` or `/var`, which are copied into the temp folder. A workspace on a volume that treats letter case differently is copied onto that volume
- Workspace analysis lints now run through the same cancellable runner as simulations, with `PWD` set to the workspace
- When a workspace can't be simulated faithfully, each affected rule shows why instead of a count. Examples: a remote `parent_config`; an `included` path more than eight folders above the workspace; a symlink loop SwiftLint would crash on; a config SwiftLint can't read; a workspace opened through a symlink; more than 20,000 files reached outside the workspace
- The sandboxed Explorer edition's workspace analysis now applies the nested `.swiftlint.yml` files beneath a workspace's own, as Studio's analysis does and as `swiftlint lint` does on the command line and in CI. Files beneath a nested config are now reported by its rules; before, the Explorer applied the workspace's root config alone to them
- The sandboxed Explorer edition no longer offers Suppress in the Violation Inspector. Suppress only marks a violation in the app's own database, so SwiftLint still reports it everywhere else. Studio keeps it, and its documentation no longer says that it adds a `// swiftlint:disable:next` comment.
- The Suppress dialog says that suppressing a violation is a temporary mark in the app, which doesn't change the code or what SwiftLint reports
- Violation details no longer show a Code Context section, which only said that loading code snippets was not yet implemented.
- The export form no longer lists "Historical trend comparison (future feature)", which couldn't be chosen.

### Removed
- The Settings window. Its four switches did nothing, among them "Check for updates automatically" and "Send anonymous usage data". The app has never sent any

### Fixed
- A SwiftLint installed with Mint is found (#387), and the welcome wizard looks in the same places as the rest of the app. It shows SwiftLint's version, where it said "Installed", and says so when SwiftLint is there but doesn't run
- A project whose path has a character such as `&`, `;`, `$` or a bracket is linted when SwiftLint comes from mise, asdf or Nix. The shell that finds SwiftLint there acted on the character, so the analysis failed for a folder called `R&D`, and part of a folder's name could run as a command
- The rules load after the welcome wizard when SwiftLint was installed while it was open. The Rules list stayed empty until you reloaded it. An error about the missing SwiftLint no longer covers the wizard, which says so itself
- Rule Audit and Simulate Impact in Rule Detail count the violations of a rule that is off. They ran SwiftLint without turning the rule on, so it had 0 and looked safe to turn on. A run that failed counted as safe too, and now shows as an error
- SwiftLint runs in the project's folder, so it applies `excluded` as it does in Terminal. Opened from the Finder, the app linted folders such as `.build` too, so expect lower counts where they are excluded
- **Disable Rule** in the Rules list, for one rule or several, turns off a rule that SwiftLint has on by default. The save went through, but the rule stayed on
- Rule Detail's Current Violations shows the rule's open violations. It always showed 0
- Suppressed and resolved marks last. Each analysis forgot them, and marking a violation started one
- The app has its icon
- The status bar no longer covers the bottom of Violations, Version History and the Config Map
- A CSV export from Violations keeps a file path with a comma in one column
- Esc cancels the configuration preview. Its shortcut was ⌘Esc
- A save keeps the comments, blank lines and line endings of a `.swiftlint.yml` with Windows line endings. With a blank line in it, such a file was written out anew, without most of its comments
- SwiftLint runs again after a save, a restored version, an import, a template, a migration or a new default configuration, whichever section is on screen (#390). The guides said so, but it ran only when you opened or refreshed Violations. So a rule you had just turned on showed a green "0 violations". Until SwiftLint finishes, or when it fails, Rule Detail, the Dashboard and Export Report say that their counts are from before
- Opening Violations while SwiftLint is running waits for that run instead of starting it over (#402). If the workspace's `.swiftlint.yml`, or a local file it pulls in, has changed since that run started, it does start over. While a first analysis runs, the Dashboard and Export Report say so, and no longer send you to Violations to start one
- With two Explorer windows on Violations, both show what an analysis found, or that it failed (#397). Only the window that started the last one did
- The number on the Dock icon follows the open workspace, whichever section is on screen. It kept the last workspace's until you opened Violations in the new one
- The Explorer runs one analysis at a time. A lint that a newer one replaced can't be stopped there, and the two ran side by side
- Saving a `.swiftlint.yml` that is a symlink writes to the file the link leads to, and keeps the link (#362). So do restoring a version of it, and creating a default configuration where the linked file is missing. All of them used to put a plain file in the link's place, which cut the project off from a config it shared. Other projects that share the file get the change too, and the app says so, with the file's path, wherever you save or restore. Version History shows the size of the file, not of the link. Rule Audit and Impact Simulation count what enabling a rule does everywhere in the project that the shared file applies.
- A crash while a config is being saved leaves the old file or the new one. For a moment there used to be none (#362).
- Export Report says so when the violations database can't be read, or that the workspace hasn't been analyzed yet (#397). It said "0 violations available for export" for both, as for a clean project. It also loads the violations of an analysis that finishes while it is on screen. Opening another workspace while it is on screen now loads that workspace's violations. It kept the last one's, and an HTML report put them under the new one's name. A report holds what the form showed when you clicked Export, whatever changes while the save window is open
- Violations says so when an analysis fails or its database can't be read or written to (#393). It showed "No Violations" for a database it couldn't read, or for a first analysis that failed, and a mark that couldn't be saved was dropped without a word. The notification "Analysis Complete" no longer comes after an analysis that failed, and an analysis that a newer one replaced no longer hides the newer one's progress when it fails
- The app opens when it can't open or update its violations database, such as a damaged one (#383). It quit at every launch until the file was moved. It now keeps violations in memory until you quit, leaves the file as it is, and says so above every section, with the reason and a button that shows the file in Finder
- The Config Map's list of files counts a file's `analyzer_rules` beside its `only_rules` (#269). SwiftLint runs both, and the notice for the same folder counted both
- The violations database gets the index that Rule Detail's count of a rule's violations needs, also in a database from before (#184). The app asked for five indexes and got one. The other three would have helped nothing and made storing an analysis slower, so it no longer asks for them
- Import Config shows the whole fetched file, in a box that scrolls (#378). It cut a long one off after about ten lines
- Rule Detail's Description no longer shows the names and values of the rule's options as loose words, such as "severity warning" (#375)
- The Template Library that the guides describe is in the sidebar, under Configuration (#374). Nothing in the app opened it. Applying a template now previews what it changes, and backs up the file it replaces
- Import Config fetches a link that was pasted with spaces or a line break around it (#371)
- When a config isn't valid YAML, the message says what is wrong, with the line and column (#370). It said "The operation couldn’t be completed. (Yams.YamlError error 2.)"
- Import Config fetches a Gist from a link without its owner's name, and when the owner's name starts with `raw`. For a link to one revision of a Gist, it says how to get a link it can import (#369)
- Import Config reads the right file for a GitHub link with a second `blob` in it, such as a folder of that name (#366)
- Repairing a `.swiftlint.yml` that SwiftLint ignores no longer turns on a custom rule that the file disables (#191, #361). With `custom_rules` in `only_rules`, which stands for all of them, the repair now lists the others by name. The same goes for the custom rules of a file that `child_config` names. `custom_rules` in `disabled_rules` now also turns off those that `only_rules` lists by name, unless nothing else would be left in it. Rule Audit, the rule list and Merge in Import Config follow the repair in this, and the change summary of a repair lists every custom rule that starts to run
- The Explorer no longer quits on some launches when two configs further down a chain name each other, one with `parent_config` and one with `child_config` (#352). On other launches it left all the configs out. It now uses them every time, except for two remote ones that a config in another folder names first, which SwiftLint always refuses. The `swiftlint` command still crashes on some runs and leaves them out on others, so SwiftLint Rule Studio keeps its warning about such configs, and its Rule Audit doesn't count with them. The Explorer no longer warns about them, and its Rule Audit counts with local ones (#356)
- The Explorer no longer quits when `.swiftlint.yml`, or a file it pulls in, is saved with something SwiftLint stops on just after the app has checked it (#279). The analysis now uses the text that was checked
- A config with hundreds of lists or mappings inside each other no longer makes the Explorer quit, or Studio during a Rule Audit (#279). Both now say that a config nested more than 100 levels deep can't be read
- In a project in a temporary folder or anywhere else under `/private`, or opened through a symlink, the Config Map no longer shows the project's own `.swiftlint.yml` as "not in effect" when SwiftLint ignores a file it pulls in (#306, #349). SwiftLint still applies the rules and their settings in that `.swiftlint.yml` there, but nothing else in it, such as `excluded` and `included`, and not in folders with a config of their own. The Config Map shows its settings and explains this, as does the warning above the other sections, and the warning about a custom rule with a SwiftLint rule's name covers it too
- In the Explorer, a project opened through a symlink is linted as `swiftlint lint` lints it (#349). `excluded` didn't keep any files out there
- Violations in a project opened through a symlink show each file's path in the project, also where `.swiftlint.yml` has `excluded` or `included` (#349). They showed the whole path then, in the list and in exports
- A save keeps the comments in a list or in a rule's settings when the last of them is further in than the edge of the file, such as a rule that is commented out at the end of `disabled_rules` (#346). Changing that list or rule wrote it out again without the comments between its entries, and the ones above the next section could be written twice. A rule that gets its new name in Version Check or the Migration Assistant now keeps the comments and the layout of its settings too, and so does `enabled_rules` when a save renames it to `opt_in_rules`
- A save keeps the comments and layout of a file that has a custom rule's `regex`, or another text of several lines, after `|+` or `>+`. It wrote the whole file out again, which lost the comments between a rule's options, and could add a line `...` at the end
- Values with the YAML tags `!!set`, `!!omap`, `!!pairs` and `!!binary` keep their tags in a save and in Rule Audit's copies of the configs (#342). With `excluded: !!set {ab}` in a rule's settings, Rule Audit counted violations that SwiftLint doesn't report, and changing another setting of the rule left the tag out of the file. A `!!set` of rules or paths, as in `disabled_rules: !!set {todo}`, is now read as the list it is to SwiftLint, and was ignored before
- A save no longer changes a custom rule's `regex`, or another text of several lines, that has a comment below it or lines that start with `#` (#340). In a file indented by four spaces the comment could become part of the regex, and the rule then found nothing; a `#` line of the regex was written twice. Rule Audit's copies of the configs had the same mistakes. A save also keeps the comments and layout of a section that ends with a text after `|` or `>`, which it wrote out again
- A `rules` block, which older versions of the app wrote, no longer counts in a file that `parent_config` or `child_config` names, or in a folder's own `.swiftlint.yml` (#341). SwiftLint doesn't know the block. Beside `only_rules` in a file that is pulled in, it made turning on a rule do nothing. The Config Map showed the rules it turns off as off, and its settings as in effect. In the workspace's own `.swiftlint.yml` the app still reads it, and a save turns it into `disabled_rules`
- Rule Audit reads the files that turning a rule on leaves alone, a folder's own `.swiftlint.yml` and those that `parent_config` or `child_config` names, as SwiftLint does where they set nothing for a rule (#339). `line_length: {}` there gives the rule its defaults, and the audit went by the `.swiftlint.yml` above it instead, so it could miss violations. It also left out settings beside `enabled: false`, and took a rule for off that only a `rules` block of an older version of the app turns off; SwiftLint knows neither
- Rule Audit counts as SwiftLint does when a `.swiftlint.yml` that `parent_config` or `child_config` names is also above files SwiftLint lints (#335). SwiftLint applies it to them once more when it finds it by another path: through a link, in another case, or in `/tmp` or `/var`, where it has two paths for each file. With only one of the workspace and an outside folder there, the audit could miss violations, and it left the rule on where that file turns it off. When SwiftLint does so for some files only, the audit stops for the rules it can no longer count, and says why
- Rule Audit applies a baseline to the same files as SwiftLint when one of the workspace and an outside folder is in `/tmp` or `/var` (#335), and also reads keys that start with a slash, which older versions of SwiftLint wrote
- Rule Audit no longer gives a wrong count for a custom rule whose `included` or `excluded`, or for `file_name` whose `excluded_paths`, matches a folder above the workspace or the path of one outside it (#335). The copy it lints has other folders there. It now stops, and names the setting and a file
- After an analysis in which SwiftLint couldn't fetch a remote `parent_config` or `child_config`, and had no copy from before, the app says that SwiftLint ignores the `.swiftlint.yml` (#323). The rule list and the Config Map showed the file's rules as if they applied, and the Config Map said that SwiftLint would fetch the file the next time
- The Config Map shows the right tree for a workspace opened through a symlink (#322). It could take a folder's config for the root one, or show no root config, and it showed nothing at all when the workspace's folder was the symlink itself. A file that `parent_config` or `child_config` names outside such a workspace, and the paths in it, are now called what they are from the real folder, in Rule Detail, Compare Configs, Branch Diff and the warnings too. Where there was no such file, they could read another one beside the symlink. As in SwiftLint, a path written out through the symlink now counts as another file than the workspace's own
- A value that SwiftLint rejects for a rule, such as `force_cast: 130` or `function_body_length: error`, no longer counts as the rule's settings where files are combined (#319). SwiftLint keeps the settings from before that file. In a `child_config`, such a value hid the file's settings in Rule Detail, which then refused changes that would work. In a `.swiftlint.yml`, it hid those of the `parent_config`, and in a folder's own config the Config Map showed it in place of the root's. Merging an import no longer replaces a rule's settings with such a value, and the preview names the rules it leaves alone. A save no longer takes a `severity` that isn't one, such as `severity: 3`, out of another rule's block, which gave the rule its defaults.
- One option that SwiftLint rejects, such as `ignores_urls: 3`, a misspelled name such as `order: getset`, or a pattern that is no regular expression, no longer lets a rule's settings count where files are combined (#329). SwiftLint rejects all of the rule's settings for it, and keeps those from before that file. The same goes for the blocks that `deployment_target`, `file_header`, `missing_docs` and `required_enum_case` don't take, such as `file_header: {enabled: true}`
- A quoted `"true"` or `'false'` for a rule, such as `todo: 'false'`, is read as the text it is to SwiftLint (#329). The app took the rule for one that is off, and a save took the line out
- Changing one option of a rule leaves out another that should be a switch, a number or a text and isn't, such as `ignores_urls: 3` (#329). SwiftLint rejected the change along with it. Rule Detail already showed the default for such an option
- A severity change leaves `required_enum_case` as it is (#329). The rule has a severity for each case, and SwiftLint rejects all its settings for one of its own
- A save no longer breaks a YAML merge key (`<<: *base`) in a rule's settings (#327). It wrote `'<<':`, which SwiftLint takes for an unknown option, so the rule lost what the key brought in. Rule Detail and Rule Audit now count that as the rule's settings too, and a save leaves sections that use an anchor as they are written, unless the rule itself or what the anchor stands for changes
- A severity written with a capital letter in a rule's block, such as `severity: Error`, is read as SwiftLint reads it. Rule Detail showed the default severity, and a save took the line out. It now stays as it is written
- When SwiftLint ignores the `.swiftlint.yml` because of a file it pulls in, or because it sets up a rule under two of its names, a warning above every section but the Config Map says so, and why (#305). Only the Config Map did, in a notice of its own, while the rule list showed the file's rules as if they applied. A custom rule in such a file no longer brings up the warning about its name
- A save in Rule Detail no longer removes a rule's error level when it is SwiftLint's default (#308). With `warning: 150` and `error: 200` for `line_length`, changing any option took `error` out, and SwiftLint then reported every long line as a warning. A new warning level now brings the error level along
- Rule Detail shows when a rule has no error level, because the file sets `warning` alone (#308), and can turn the error level on and off. It showed the default one
- Simulate Impact in Rule Detail measures the rule with the options a save would write. An option you had put back to its default, without saving yet, still had the value from the file
- Adding a number to a list in Rule Detail, or taking one out, writes numbers (#309). They were written as texts, such as `'60'` in `allowed_numbers` for `no_magic_numbers`, and SwiftLint then ignored all of the rule's settings. The same goes for the lists in `order` for `file_types_order` and `type_contents_order`, and the blocks in `exclude_ranges` for `number_separator` and `allowed_transitive_imports` for `unused_import`, which can be taken out but not added. What was written as texts before is put right when you next change the list
- Rule Detail shows a list option that the file gives as a single value, such as `test_parent_classes: MyTestCase`. It showed the default list, and adding an entry dropped the value
- Rule Detail shows the limits a file gives as a list, such as `line_length: [100, 150]`, and a save keeps them (#311). It showed SwiftLint's defaults, and a save of any option replaced the list
- Turning a rule on in Rule Detail leaves its settings as they are written. It took out an option that was set to its default, and the comments on that line
- Compare Configs, Branch Diff, the Config Map and the change summary read a list of limits as SwiftLint does: numbers written like `0x64` or `1_000` don't count, and those after the second are left out
- Rule Detail shows the severity and options that a `parent_config` or `child_config` gives a rule, and says which file they come from (#312). It showed SwiftLint's defaults. SwiftLint takes all of a rule's settings from the last file that has any, so changing one option in Rule Detail, or the severity in the Rule Browser, dropped the others that a `parent_config` sets. Now they are written to `.swiftlint.yml` with it
- A save keeps an entry such as `line_length: {}` where a `parent_config` has settings for the rule (#312). SwiftLint uses the defaults for it, and without the entry the rule got those of the `parent_config`
- A change to a rule's severity or options is refused, with the reason, when a `child_config` has settings for the rule (#312). SwiftLint reads that file last, so the change did nothing. **Set Severity** leaves out such rules and names them
- Compare Configs, Branch Diff and the change summary know that a list, a number or text SwiftLint can't read, such as `line_length: [a]`, undoes what a `parent_config` sets for some rules
- Rule Detail keeps the access levels under `warning` for `missing_docs` when they are the default and the file has some under `error` (#316). It took them out, and SwiftLint then has none under `warning`. For a file with `error` alone, the form shows none too. A save writes a level once that is under `warning` twice, or under both: SwiftLint ignores all of the rule's settings otherwise
- Rule Detail offers the options of `file_name` (#310). SwiftLint prints one of them with a backslash that YAML doesn't allow there, and the app gave up on all six
- The Config Map says when SwiftLint refuses the root config and the files it pulls in with `parent_config` and `child_config`, and why (#182): they name each other in a circle, one has a second parent or child, a file has `only_rules` beside `opt_in_rules` or `disabled_rules`, a file sets up a rule under two of its names, or a remote file names a local one. SwiftLint uses its defaults then, but the Config Map showed their settings. When the files don't fit together, or the reason is in a `parent_config` or `child_config`, the rule list and the warning about a custom rule with the name of one of SwiftLint's own no longer count what those files say
- Starting an analysis cancels the one that is running, also when that one had cancelled another. Before, the older one could finish as well, and the app took the newest for done while it was still running
- The Config Map follows changes to the configuration files while it is open: those made in another app, and a remote config that SwiftLint has fetched (#303). The selected folder stays selected
- The rule list, the open rule and the banners follow a remote `parent_config` or `child_config` that SwiftLint has fetched for an analysis (#303). They showed what the app had read before, until you went to another app and came back
- The Config Map's warning about a custom rule with the name of one of SwiftLint's own also covers the custom rules of a `parent_config` or `child_config` (#300). It no longer names a custom rule whose settings SwiftLint can't use, which never runs, and no longer says that both rules run, as SwiftLint's own may be off
- **Copy for PR** keeps the stars and underscores of paths and settings, such as `Sources/**/Generated`, which GitHub took for bold or italic type (#292). A line with such a value has its values in code, so GitHub doesn't take `@objc` for a person either. A custom rule no longer links to a page in SwiftLint's documentation that doesn't exist
- Branch Diff compares the `.swiftlint.yml` of the project that is open (#291). For a project in a folder of its repository, it read the branch's file at the top of the repository instead. It now also reads the files a `parent_config` or `child_config` names as the branch has them, and follows links, also those with an absolute path (#363)
- Compare Configs, Branch Diff and the change summary count what a `parent_config` or `child_config` sets, as SwiftLint merges it: rules' settings, custom rules, paths, the reporter and options such as `warning_threshold` (#296). They compared only the file's own, so a rule whose settings moved to the parent looked changed. `Pods/` and `Pods` no longer count as two paths
- The Config Map no longer takes back a folder that a `parent_config` excludes when the project includes it and both write it with a `/` at the end, as SwiftLint goes on excluding it
- Branch Diff says that no branch is checked out while a tag or a single commit is, and offers every branch (#294). It listed "(HEAD detached at …)" as a branch
- Branch Diff clears the comparison when another branch is chosen (#295). The old one stayed, under the new branch's name
- Branch Diff follows the workspace when another one is opened with it on screen (#293). It went on showing the one before
- A Swift project inside a folder named `Build`, `Pods`, `Carthage`, `DerivedData` or `node_modules` can be opened (#288). Before, the app said it wasn't a Swift project unless it had a Swift file, a package or an Xcode project at its top, and Rule Audit left out how many files it had checked. In `/tmp` and `/var` the app now looks for Swift files as deep as elsewhere
- A suppressed or resolved violation keeps its mark when its line moves, and when a number in SwiftLint's message about it changes (#283). Before, adding a line above it was enough to lose the mark and its reason. An edit to the line itself now makes it a new violation
- An HTML export shows the right line of code for a violation in a file with Windows line endings. SwiftLint counts each of those as two lines, and the export counted one
- A workspace keeps its violations, and the ones suppressed or resolved, when it is no longer among the 10 recent workspaces (#281). Before, they were forgotten once it dropped off the list, was removed from it, or was on a disk that wasn't connected when the app started
- A suppressed or resolved violation keeps its own mark when the same rule is broken more than once in its line. Before, the next analysis put the first one's mark on all of them, so suppressing the second one was forgotten, and suppressing the first also hid any other
- **Suppress Selected** no longer replaces the reason of a violation that is already suppressed
- The Violation Inspector shows the right path for a file in a folder beside the workspace whose name starts with the workspace's, such as `../AppShared` for a workspace `App`. Before, it cut the path to `Shared/A.swift`, so Open in Xcode couldn't find the file. A suppressed or resolved violation in such a file has to be marked again once
- The sandboxed Explorer edition no longer quits on some configurations SwiftLint itself stops on (#177). It now names the file and says what is wrong with it when a `.swiftlint.yml` has a list or a mapping for a key, as in `[a, b]: c`, or when SwiftLint's saved copy of a remote `parent_config` or `child_config` requires another SwiftLint version. A nested `.swiftlint.yml` saved half-typed while an analysis starts no longer ends the app either
- A list or a mapping for a key no longer makes Studio quit during a Rule Audit. The app says it can't read such a file, where it used to leave the entry out, and when `swiftlint` crashes the error says so
- Rule Audit and Impact Simulation count as SwiftLint does where a folder's name in the workspace's path holds an accented letter stored as one character, as `mkdir` in Terminal stores a typed one (#209). With `excluded` set, SwiftLint 0.65.1 applies the nearest `.swiftlint.yml` above such a workspace to its files, and leaves out none of the files `excluded` names. The simulation did neither, so it could call a rule safe that isn't
- They also count a file `excluded` names where the workspace's path holds an accent or an emoji, however stored: SwiftLint 0.65.1 misses such an entry there and lints the file (#195). The same goes for a folder outside the workspace that a link leads to
- They also count the files behind a link to a folder outside the one holding the workspace when `excluded` takes that holding folder, or has a pattern that starts in it, such as `../.*`, `../**/P.swift` or `..` (#201). The entry matched the simulation's own copy of those files, so a rule broken only there looked safe to enable
- In a workspace in `/tmp` or `/var`, they apply an `excluded` entry with a wildcard that is written with `/private` in front only where SwiftLint does (#204). In a `.swiftlint.yml` with no `parent_config`, SwiftLint 0.65.1 matches nothing with one, so a rule broken only in those files looked safe to enable. The audit also failed with "No lintable files found" where such an entry cancels out another configuration's `included`, and missed a wildcard entry starting with `${PWD}`
- They count the files of a folder that `included` names by its other macOS path, `/System/Volumes/Data/…`, once when something is `excluded`, and leave out those an exclusion takes, as SwiftLint does (#250). A pattern there counts each file it matches as often as SwiftLint does
- In a workspace in `/tmp` or `/var`, they no longer refuse an `included` path outside those folders for being too far away, too large, or one that leads round in a circle. SwiftLint finds nothing by such a path in a `.swiftlint.yml` with no `parent_config`
- They no longer refuse an `excluded` pattern that starts further up than the folder holding the workspace, such as `../../*/Gen`, or an `included` path that has braces but no wildcard, which SwiftLint takes for a plain name
- They no longer copy all of `/tmp`, `/var` or `/etc` for a workspace elsewhere that includes a folder there and excludes something (#330). With more than 20,000 entries in it, the audit failed, as it still does for a wildcard right below one of the three
- For a workspace outside `/tmp` and `/var` that takes in files from there, they stop with a reason where an `excluded` pattern may match paths with `/private` in front, such as `/private/**/Gen`, and would come out differently in the simulation's copy. They used to ignore some of these patterns and count the files
- They count a file in or outside `/tmp` as often as SwiftLint lints it when several links or `included` entries lead to it (#331). In a workspace in `/tmp` or `/var` that excludes something, a file elsewhere counted twice, and in any other workspace one in `/tmp` or `/var` that SwiftLint lints by both its paths, with `/private` and without, counted once
- They read an `excluded` or `included` list that holds an unquoted `yes`, `no`, `on`, `off`, or a number written like `0x10` or `1_000`, as SwiftLint does: as text (#275). They used to take such a list for empty, and left out the files behind links to folders outside the workspace, so a rule broken only there looked safe to enable. A `parent_config` or `child_config` with such a name is now found too
- A `.swiftlint.yml` in the home folder no longer stops the audit of a workspace elsewhere whose configuration reaches folders beside it
- Turning `custom_rules` on or off works beneath an `only_rules`, in a `parent_config` or in the file itself (#221). SwiftLint goes by each custom rule's own name there, so the app now writes those names too. Beneath a parent's `only_rules`, turning it off used to leave the custom rules running, and turning it on started none, though the app showed the change as made. Rule Audit counts the custom rules that turning it on would start
- `custom_rules` shows as on when `only_rules` names a custom rule but not `custom_rules`, as SwiftLint runs that rule (#128)
- The change summary and Compare Configs list a custom rule that starts or stops while others go on running, or that only one project's `parent_config` defines
- The Config Map shows which custom rules run beneath an `only_rules`, as SwiftLint goes by the name of each one there (#265). `custom_rules` shows as on while any of them runs, each one that runs has a row with the file that turned it on, and the count of rules includes them. Before, `disabled_rules: [custom_rules]` beneath a parent's `only_rules` showed them as off though they ran, and `opt_in_rules: [custom_rules]` as on though it starts none of the rules defined before it. `custom_rules` in `only_rules` shows as off where it starts none either, such as where no file defines a custom rule. A custom rule that a list turns on also shows as off where `custom_rules` is disabled
- A custom rule whose settings SwiftLint can't use no longer counts as one that runs (#267). SwiftLint drops one with a `regex`, `included` or `excluded` pattern that doesn't compile, or an unknown `severity`, `match_kinds` or `execution_mode`. The Config Map now shows it as "off (invalid settings)", and turning `custom_rules` on no longer lists it. The change summary's "only the N rules it lists run now" leaves it out too, and counts custom rules one by one
- Saving a change previewed from the rule list, or the rule-lists banner's fix, keeps edits made to `.swiftlint.yml` in another app since the preview opened (#245). It used to put the file back as it was then, plus the change. Now, if the file has changed, the preview opens again with the change to the file as it is, and a note says so. When a save from the rule list fails, the preview closes so that the message can be read
- The Config Map reads `all` in `opt_in_rules` and `analyzer_rules` as every rule of that kind, as SwiftLint does, not as a rule called `all`. An opt-in or analyzer rule that has settings but that no list turns on now shows as "off (not opted in)", not with its severity. If the map opens before SwiftLint's rules have loaded, it says what it can't tell yet, then corrects itself (#255)
- The Config Map shows the workspace opened last. When another one was opened with the map on screen, it went on showing the one before
- An opt-in or analyzer rule listed in `disabled_rules` as well as `opt_in_rules` or `analyzer_rules` now shows as off, as SwiftLint runs it. The rule browser, Rule Detail, the dashboard's counts, the health score and Rule Audit showed it as on, while the change summary and Compare Configs already said `disabled_rules` wins.
- The health score's "No Deprecated Rules" part counts the renamed, deprecated and removed rules the configuration names, 25 points off for each. It always scored 100 before, so the overall score of a configuration with such rules drops by up to 10 points. An old name the installed SwiftLint still has as a rule doesn't count (#119)
- Rule Detail's "Current Violations" says "Not analyzed yet" until the workspace's first analysis finishes, instead of a green 0 that looked the same as a clean workspace (#122)
- Saving no longer writes a `.swiftlint.yml` SwiftLint rejects (#83). With `only_rules` in use, enabling a rule added it to `opt_in_rules` (and an analyzer rule to both `only_rules` and `analyzer_rules`); SwiftLint refuses `opt_in_rules` or `disabled_rules` beside `only_rules` and falls back to its defaults, ignoring `included` and `excluded`. Rules now go to the list SwiftLint reads in each mode, and a save that would produce a rejected file is refused.
- A configuration SwiftLint already rejects for this reason is flagged in a banner, with a fix to review before it's saved; the rule browser, Rule Audit and imports no longer save a change that leaves such a file rejected.
- The repair of a configuration SwiftLint ignores because of `only_rules` beside another list (#175):
  - Its summary says what really changes. SwiftLint runs its default rules until the repair, so the summary now lists the ones that stop running, and the settings, paths and options that take effect. It used to list only the opt-in rules turned on. Version History, Compare Configs, Branch Diff and the import preview compare such a file the same way, and say that SwiftLint ignores it.
  - A disabled analyzer rule leaves `analyzer_rules` even when `only_rules` lists nothing but disabled rules. It used to stay there, so it started to run.
  - The Rule Browser saves a change that settles the clash itself, such as turning on the only rule in `disabled_rules`, as Rule Detail and Rule Audit do. The Migration Assistant previews such a change too. Both used to refuse any change to such a file.
- Saving keeps comments it used to delete when a section goes from `.swiftlint.yml`: the ones above `opt_in_rules` and `disabled_rules` when the banner's fix moves those rules into `only_rules`, which its preview showed as kept; a renamed rule's, when its new name already has settings; and a comment standing on its own below the section.
- A `.swiftlint.yml` that starts with `---` is edited in place like any other (#148). The first save used to write out the whole file again, without the `---`, the blank lines and most comments.
- Rule Detail and the Rule Browser find a rule's settings under its deprecated name (`variable_name` for `identifier_name`) and as a bare severity (`force_cast: error`). They used to look only for a block under the current name:
  - Rule Detail showed the default severity and options instead of the file's. Saving any change replaced `force_cast: error` with the default severity, or added a second block under the current name. SwiftLint ignores a file with settings under both names. Setting a severity in the Rule Browser did the same.
  - Turning a rule off left those settings in the file, so SwiftLint warned about them on every run.
- Merging an imported config finds a rule's settings the same way. It used to save a second block when the import and the file used different names for a rule, and SwiftLint then ignored the whole file. It also dropped an imported bare severity such as `force_cast: error`, and the preview called an import with nothing else in it empty.
- Merging an imported config no longer drops part of it without saying so (#145). Custom rules, settings such as `line_length: [120, 200]`, and options such as `strict` and `warning_threshold` now arrive. Merge leaves out options that name a file, such as `baseline`, and the preview says so. `force_cast: false`, which SwiftLint can't read, no longer removes the file's own settings for the rule, and the preview explains that it changes nothing. An import with only custom rules isn't called empty any more.
- The import preview counts the changes that the chosen mode makes (#146). It always counted Replace's, though Merge is chosen at first. When SwiftLint rejects the project's own `.swiftlint.yml`, the preview says that Merge can't be used until it's repaired, instead of leaving that to Apply Import.
- The change summary, Compare Configs and Branch Diff read a bare severity such as `force_cast: error` as the rule's setting. They used to list it under other changes, report a difference from a block with the same severity, and add "force_cast removed" when the rule was turned off. Changing it in the app was shown as "severity: default → warning" even when it was `error`.
- Setting a severity for `custom_rules` in the Rule Browser no longer replaces the custom rules in the file.
- A rule list, `included` or `excluded` written as a single string (`only_rules: force_cast`, `excluded: Pods`) is read as a one-entry list, as SwiftLint reads it, instead of being dropped on the next save. A list with no entries (`opt_in_rules:` or `~`) is read as no list. The deprecated `enabled_rules` is read when `opt_in_rules` is absent, and written back as `opt_in_rules`.
- A rule option holding a list of mappings, such as `number_separator`'s `exclude_ranges`, is saved as valid YAML. Saving any change used to misalign the second key of each entry, so SwiftLint could no longer parse the file and fell back to its default configuration.
- The version compatibility report and the Migration Assistant no longer rename live rules. Their rename table listed rules that still exist under their own names, such as `generic_type_name` and `multiple_closures_with_trailing_closure`, so "Fix" rewrote a valid config to run a different rule. The table now holds only renames SwiftLint itself resolves through an alias. Every rename, deprecation, removal and rule-addition version is dated from the SwiftLint release that first ships it, and a test pins the table against the linked SwiftLint.
- A rule written as a severity shorthand (`redundant_self_in_closure: error`) is now reported and renamed, and the Migration Assistant offers Apply for a change that touches only such rules or a rule list, instead of saying "No changes needed".
- The Migration Assistant no longer removes the last rule in `only_rules`. With `only_rules: [inert_defer]`, a migration to SwiftLint 0.58.0, which has no such rule, deleted the list, and SwiftLint then ran its default rules instead of none. The plan now has a manual step that asks you to add the rules you want first.
- A custom rule with the name of a rule SwiftLint removed, such as `valid_docs`, is no longer taken for that rule by Version Check, the Migration Assistant or the health score, whether it is defined in the same file or in a config that file pulls in with `parent_config` or `child_config` (#186). A migration past the removal used to take its name out of `only_rules` or `disabled_rules`, which turned the custom rule off or on.
- A custom rule that a YAML merge key (`<<: *shared`) brings in to `custom_rules` counts as one of the file's own. The app used to miss its name, so a migration could take it out of the rule lists if a removed SwiftLint rule had the same one.
- The Config Map finds a `parent_config` or `child_config` whose path starts with `~/` or holds an environment variable such as `${HOME}`, as SwiftLint does. It used to leave such a file out.
- Version Check and the Migration Assistant agree about renamed, deprecated and removed rules (#174):
  - Version Check lists a renamed rule once, under Renamed Rules with its explanation. It used to list it under Deprecated Rules too, and count one problem as 2 issues.
  - The Migration Assistant removes every rule the installed SwiftLint no longer has. It used to leave one that was gone before the previous version, such as `inert_defer` in a migration from 0.64.1 to 0.65.0, though Version Check said it had to go and had no way to remove it.
  - The Migration Assistant names a rule that still works but is deprecated with no replacement, as a manual step. It used to say nothing about it.
- Renaming a rule whose new name is already configured merges the two configurations instead of dropping the old one's settings.
- A pre-release SwiftLint (`0.50.0-rc.1`) is treated as older than its release, so it isn't told to rename to, or enable, a rule that only exists from the release on. A leading `v` is ignored.
- `enabled_rules` and `indentation` are no longer reported as rules.
- Rule Audit no longer reports a rule as "Safe to enable" when its simulation failed. A failed simulation used to count as 0 violations; it now shows as an error with its reason and is never counted safe or enabled by "Enable all safe rules"
- Analyzer rules, which `swiftlint lint` never runs, are shown as "Can't be measured here" instead of measuring 0; in the sandboxed edition, so are rules that need SourceKit
- Simulations now count what enabling a rule really does in workspaces that use symlinks, `included`/`excluded` (list or single-string form), `**` and brace globs, `parent_config`/`child_config`, folders beside the workspace (`../Shared`), or a repository config pulled in by a package opened on its own (`parent_config: ../../.swiftlint.yml`)
- A rule is simulated as Enable enables it: in the root config and the configs it pulls in. A nested config that disables the rule still disables it beneath it, as it will after Enable
- A rule disabled under a deprecated name (`variable_name`, `if_let_shadowing`, `redundant_optional_initialization`, `operator_whitespace`, `redundant_self_in_closure`) is now enabled and counted
- Validation now flags a rule listed in both `opt_in_rules` and `disabled_rules` under two names, one of them a deprecated alias (`if_let_shadowing` beside `shorthand_optional_binding`) (#101). SwiftLint reads this the same way as a rule listed twice under one name: the rule doesn't run. The error names the rule as you wrote it
- The Config Map reads a deprecated alias in a nested config's rule lists as its rule, as SwiftLint does (#101). A child config's `disabled_rules: [if_let_shadowing]` now turns off the `shorthand_optional_binding` its parent opts in. Before, the rule showed as opted in, with `if_let_shadowing` as a separate disabled row. Each rule is now one row, under its current name, and `only_rules` counts it once, in the tree badge as in the inspector. The same goes for a rule's settings: a child's `identifier_name:` overrides its parent's `variable_name:`
- The Config Map reads an empty `only_rules: []` as no list, as SwiftLint does. It used to say only 0 rules run there, and beneath a parent's `only_rules` it replaced the parent's list with an empty one
- The Config Map reads a nested config beneath a parent's `only_rules` as SwiftLint does. A config without `only_rules` of its own edits its parent's: its `opt_in_rules` and `analyzer_rules` add rules, and its `disabled_rules` remove them. Before, the parent's list applied unchanged. With `only_rules: [force_cast, force_try]` at the root and `disabled_rules: [force_try]` plus `opt_in_rules: [empty_count]` in a folder, the Config Map said `force_try` ran there and `empty_count` didn't, the reverse of SwiftLint. A config's `analyzer_rules` now join its own `only_rules`, and a nested `only_rules` no longer shows rules its parent disabled as off
- With `only_rules` in effect, the Config Map lists each rule that runs, with the config that added it, and shows a rule configured outside the list as off rather than with its severity
- The Config Map shows settings written as a severity on its own (`force_cast: error`) or as a list of levels (`line_length: [120, 200]`), and counts them in the folder list (#151). It used to leave them out, though SwiftLint applies them, so a nested `force_cast: warning` didn't show as overriding the root's `error`, and its folder was said to have no rule changes
- A `.swiftlint.yml` with nothing in it, only comments or a lone `---`, is read as an empty configuration, as SwiftLint reads it. Before, the Config Map called a nested one a "parse error" (#152). For a project's own file, the Rule Browser, Rule Detail, Rule Audit and the Dashboard said it couldn't be read, so no rule could be changed there. The first change now goes below the file's comments. Compare Configs, Branch Diff, Version History, Import Config, Version Check and the Migration Assistant read such a file too, and a nested one with only a `---` no longer stops a simulation
- Removing the last setting from a `.swiftlint.yml`, such as turning back on the only rule in `disabled_rules`, keeps the comments that stand on their own. It used to leave the file with nothing but `{}`. Replacing the file with an imported one that holds only comments keeps those comments in the same way
- The Config Map applies to a folder the root config and the nearest nested `.swiftlint.yml` at or above it, and no other, as SwiftLint does. A config in a folder between them no longer counts there: with `Sub/.swiftlint.yml` disabling `empty_count` the root opts in, files in `Sub/Deeper` beside their own `.swiftlint.yml` run `empty_count`, as SwiftLint runs it. Before, the Config Map showed it off there. The inspector now names the nested configs above a folder that don't apply there, and the Config Tree marks a nested config inside another as replacing it
- The Config Map counts a `.swiftlint.yml` in the workspace that the root config pulls in with `parent_config` or `child_config` as part of the root's settings, in every folder, as SwiftLint does. It used to apply only beneath its own folder, and a `parent_config` on top of the root's settings instead of beneath them. Its `excluded`/`included` are no longer flagged as ignored
- The Config Map counts the configs the root config pulls in from beyond the workspace's `.swiftlint.yml` files as part of the root's settings, in every folder, as SwiftLint does: a package's `parent_config: ../../.swiftlint.yml`, a file under another name (`child_config: Config/strict.yml`), and a remote config, read from the copy SwiftLint keeps in the workspace each time it lints. Before, it dropped them, so a package opened on its own showed none of the rules it inherits from its repository. Each is a layer named by its path from the workspace or its URL, and the rules it sets say so. A remote config SwiftLint hasn't fetched yet contributes nothing, and the inspector says so. With no folder of their own in the Config Tree, they are named on the root's row ("pulls in ../../.swiftlint.yml")
- The Config Map's `excluded` merges the root config's with those of the configs it pulls in, as SwiftLint does, each entry shown as a path from the workspace (`../../Pods` for `Pods` in `../../.swiftlint.yml`) with the config that wrote it. A config's `included` takes back an earlier config's exclusion of the same path, and its `excluded` drops an earlier inclusion. Before, only the root config's own `excluded` was shown. The reporter is now the first config's of the root configuration, as SwiftLint picks it: with a `parent_config`, the root config's own `reporter` doesn't apply
- The Config Map says when SwiftLint ignores the root config because it can't read it, or a file it pulls in with `parent_config` or `child_config` (#172). SwiftLint then uses its default configuration in place of them all, `excluded` and `included` too, and applies only nested configs on top. Before, the Config Map left out the broken file alone and showed the rest as in effect. The root's row and its layers are now marked "not in effect", and the inspector names the file
- The Config Map reads `${PWD}` at the start of an `included` or `excluded` entry, or of a `parent_config` or `child_config`, as the workspace, as SwiftLint does when it runs there (#172). It used to show `${PWD}/Generated` as a folder of that name, and left out a config named that way
- `custom_rules` now counts the violations of every custom rule; it used to measure 0
- A config's `baseline:` filters simulated violations as it filters real ones, and `write_baseline:` is never written by a simulation, so the user's baseline file is left alone
- An `included`/`excluded` list containing a non-string entry is ignored, as SwiftLint ignores it
- `${PWD}` in `included`/`excluded` now refers to the workspace in both analysis and simulation lints
- Rule Audit and Impact Simulation follow a `parent_config` or `child_config` whose path holds an environment variable, such as `${PWD}/base.yml`, as SwiftLint does (#181). They used to leave out the settings of one named from `${PWD}`, or with a variable part way through a relative path, without saying so. They fill in the variables in `included`, `excluded` and `baseline` too
- Rule Audit and Impact Simulation follow a symlink that an absolute or `${PWD}` path reaches through a `..`, such as `${PWD}/../kit/Link`, as SwiftLint does (#219), and leave out an outside folder that `excluded` names with one, such as `${PWD}/../../kit` (#196)
- Rule Audit and Impact Simulation count the files in a folder that a configuration includes and its `parent_config` excludes by an absolute path, as SwiftLint does, when `parent_config` spells a folder in another case than on disk, such as `../WS/base.yml` for `../ws/base.yml` (#224). They used to leave those files out
- Rule Audit and Impact Simulation no longer fail with "No lintable files found" when one configuration includes a folder further up than the workspace's parent and another excludes it by an absolute path (#226). SwiftLint drops such an `included` entry and lints the workspace, and so do they
- Rule Audit and Impact Simulation read an absolute `included` or `excluded` path ending in `/.` or `/..` as SwiftLint does, as one ending in `/`, which isn't the same as one without (#227). They read a relative path with a doubled slash before a `..`, such as `..//../Kit`, as it does too
- Rule Audit and Impact Simulation leave out what an `excluded` entry names when it spells a folder above the workspace, or a folder outside it that a symlink leads to, in another case than on disk, such as `../../KIT` for `../../kit` (#194). SwiftLint ignores case there, and they used to count those files
- On a case-sensitive volume, Rule Audit and Impact Simulation apply an `excluded` entry to every folder it matches when symlinks lead to folders that differ only in case, such as `lib` and `LIB` (#231). SwiftLint ignores case there; they used to exclude only one of them and count the other's files
- On a case-sensitive volume, Rule Audit and Impact Simulation no longer take a folder whose path differs from the workspace's only in case, such as `TOP/ws` beside `top/ws`, for the workspace (#247). They used to miss the files `included` names there, and to ignore a `parent_config` or `child_config` there
- Rule Audit and Impact Simulation work for a workspace on a case-sensitive volume when `included` names a folder outside it that doesn't exist. They used to refuse it, saying that folder was on a volume that ignores case
- Rule Audit and Impact Simulation work with a `parent_config`, `child_config` or `included` path written absolute, from `~/`, or from a variable such as `${HOME}`, when it leads no more than eight folders above the workspace. They used to refuse the first two
- The Config Map fills in environment variables anywhere in an `included` or `excluded` entry, not just `${PWD}` at its start, and reads `~/` as the home folder there
- On a case-sensitive volume, files whose names differ only in case are no longer merged in the simulation's copy
- Cancelling an audit, closing the workspace or leaving the audit stops the SwiftLint run in progress (SIGTERM, then SIGKILL) and removes its temporary copy; abandoned copies from a crash are cleaned up after a day, and a copy still in use is never removed
- The sandboxed Explorer edition no longer quits on a nested `.swiftlint.yml` SwiftLint can't use in three places its check used to miss: above a config the workspace's own pulls in with `child_config`, beside an `included` folder that is a link, and above a workspace opened in `/tmp` or `/var`. The analysis or Rule Audit fails with the reason instead, as for other nested configs. A config beside a link's target, which SwiftLint never reads, no longer fails them
- The sandboxed Explorer edition now applies a `.swiftlint.yml` above a workspace opened in `/tmp` or `/var` whose own config names no `parent_config` or `child_config` and has no `excluded`, as Studio and `swiftlint lint` do (#102). It used to stop at the workspace's own config, so the two editions reported different violations for the same workspace. A config there that the sandbox lets the Explorer see but not read now fails the analysis with the reason, as it already did for such a workspace with no config or with a `child_config`
- In the Explorer, an `excluded` entry naming a folder symlink in a workspace opened in `/tmp` or `/var` no longer skips it, as in `swiftlint lint`: SwiftLint keeps `/private` on the patterns but not on the link's path. Excluded folders that aren't symlinks are skipped as before. A symlink there to a folder outside the workspace is now linted. A symlink that loops back into a folder holding it is refused (`swiftlint lint` crashes on it), and the refusal now says to exclude the folder that holds the link, or remove it, instead of telling you to add it to `excluded`
- When the Explorer refuses a symlink loop, the reason names the symlink that loops, not another one on the way to it, and names both when only the two together loop. It suggests an `excluded` entry only after checking that SwiftLint then stays out of the loop and still lints what `included` names; otherwise it says to remove the link. Before, following it could bring the refusal back, or lint files outside `included` (#118)
- Rule Audit no longer refuses a workspace in `/tmp` or `/var` whose symlink loop lies inside an excluded folder that `swiftlint lint` never walks into. There SwiftLint does skip an excluded folder, but never a symlink, the folder a symlink leads into, or the folder an `included` walk starts from, so a loop behind one of those is still refused. The reason no longer says to add the symlink to `excluded`, which SwiftLint ignores there; it names the folder to exclude when that would keep SwiftLint out, and otherwise says to remove the link
- Rule Audit no longer leaves out of its copy a symlink that `swiftlint lint` follows on the way to what it lints, when the same symlink comes back round only on a route SwiftLint never takes. The files behind it went uncounted. It now also refuses an `included` entry that runs through a symlink back into a folder holding it, and a loop beneath a walk an `included` entry starts, which SwiftLint crashes on and the audit used to measure
- Rule Audit applies an `excluded` entry written as an absolute path, from `~/`, or climbing above the folder holding the workspace in its copy of the workspace as `swiftlint lint` applies it in the workspace. The copy used to keep such an entry as written, still naming the original folders, so it counted the files the entry excludes. An entry whose folders start above the workspace's folder with a pattern, which the copy can't place, is refused
- Rule Audit counts a `.swift` file an `included` entry names through a symlink that leads back into a folder holding it, which `swiftlint lint` lints through the link once; the copy used to leave the link out and count nothing there. With nothing excluded, it no longer refuses an `included` entry through such a link either
- With `excluded` set, Rule Audit reads an `included` folder beside the workspace spelled through a symlink as `swiftlint lint` does, by its real path: it no longer counts its files twice when another link reaches them, ignores an exclusion naming their real place, or applies one written through the link
- Rule Audit no longer trusts a parent config's `excluded` entry that SwiftLint drops because a child config includes the same path, which let it measure a workspace `swiftlint lint` crashes on
- Rule Audit refuses a workspace whose path above it holds a `[` when the configuration has `included` or `excluded` entries: SwiftLint reads the `[` as a pattern, so those entries name nothing there, and the audit used to count as if they did
- Outside `/tmp` and `/var`, Rule Audit no longer refuses a workspace whose symlink loop SwiftLint never reaches because an excluded folder or symlink lies on the way to it: `swiftlint lint` matches every folder and symlink it meets by its real path and skips an excluded one, as it does the looping symlink itself. When it does refuse a loop, the reason names the symlink by its real path, which is what an `excluded` entry has to name, written so SwiftLint doesn't read it as a glob. Outside `/tmp` and `/var` it no longer counts on an exclusion matching a path that holds an accented letter or an emoji, which SwiftLint may match short and walk on
- Rule Audit matches `excluded` globs as SwiftLint does, and counts on an exclusion only where SwiftLint surely applies it: a `*` followed by more of the pattern no longer reaches past where SwiftLint's matcher stops (so `*/**/Gen/*/Mocks` doesn't take `A/Gen/B/Gen/Mocks`), a `[` inside brackets stands for itself, a range running backwards matches nothing, `&`, `~` or `|` inside brackets match nothing, and a path must match both minding and ignoring case, as SwiftLint ignores it. It used to think some symlinks excluded that SwiftLint follows round until it crashes
- Rule Audit no longer refuses these workspaces with symlink loops, which `swiftlint lint` gets out of (#176). Where the configuration alone doesn't settle it, the audit now follows SwiftLint's own steps through the folders. It still refuses a loop that never ends, and a workspace where it can't tell what SwiftLint does or where SwiftLint would lint other files in the copy; the reason says which:
  - an `excluded` entry keeps SwiftLint out of the loop, and the path has an accented letter or an emoji in it
  - the `excluded` entry and the folder differ only in case (`excluded: [vendor]` for `Vendor/`)
  - in `/tmp` or `/var`, SwiftLint goes through the loop once and is kept out the second time
  - an `included` entry goes through a symlink to a folder that holds the workspace
- Rule Audit no longer fails with "a file with the same name already exists" when an `included` entry beside the workspace is written in another case than the folder (`../SHARED` for `Shared/`) and a symlink leads there too.
- Rule Audit counts files outside the workspace that it used to leave out, so a rule broken only there looked safe to enable:
  - a file an `included` entry names (`../Shared/Model.swift`, `../Package.swift`)
  - with nothing excluded, the files in an `included` folder that is itself a symlink (`../Shared` linking to `../Common`), and those an entry reaches through a symlink in the workspace to a folder holding it
  - what an `included` entry names that climbs above the workspace and comes back (`../../App/Sources`)
- Rule Audit says it can't simulate a workspace where an `included` pattern, or a second symlink, leads to files through a symlink to a folder holding the workspace. It used to leave those files out of the count without a word.
- Rule Audit counts files once when a symlink in a folder beside the workspace leads to a folder holding the workspace (#193). Its copy held the workspace twice there, so it used to count files twice, or ones `excluded` leaves out. It also no longer refuses a workspace where SwiftLint goes once through a looping symlink to such a folder, before an exclusion stops it, and lints what else is there.
- Rule Audit applies `excluded` to a file right in a folder holding the workspace that a symlink in the workspace leads to, as `swiftlint lint` does (#200). It used to count one that an entry such as `../P.swift` names, and leave out one that only looked excluded in its copy, as with `../*/P.swift`.
- Rule Audit gives the real path of a file a symlink leads to further out when `included` names a file in the folder holding the workspace. It used to give one inside its own copy (#203).
- Rule Audit leaves out what `excluded` or a `baseline` covers in a folder outside the workspace when symlinks lead to files in that folder and in one that holds it. It used to count those files (#208).
- Rule Audit leaves out what a `baseline` covers when `included` names files beside the workspace through a symlink, or in another case than on disk (`../KIT` for `Kit`), as `swiftlint lint` does (#205). It used to count those violations.
- Rule Audit no longer leaves out violations in files beside the workspace that a `baseline` names by another path than `included` does now, through a symlink or, in `/tmp` and `/var`, with `/private` in front. `swiftlint lint` reports them, so the rule could look safe to enable.
- Rule Audit counts files that a symlink back to the workspace leads to beside it, when a `.swiftlint.yml` above them turns the rule off, as `swiftlint lint` does (#197). It used to count none there, so the rule looked safe to enable. The same goes for a folder whose own `.swiftlint.yml` is a symlink to the workspace's, and for a workspace whose `.swiftlint.yml`, or parent configuration, is a symlink.
- Rule Audit counts the files behind symlinks when one config excludes a folder another includes, and SwiftLint keeps the exclusion: in `/tmp` and `/var`, and anywhere for an `included` entry with a slash at the end, such as `Sources/` (#202)
- A rule that a `parent_config` turns off, or leaves out of its `only_rules`, shows as off in the Rule Browser, Rule Detail, Rule Audit, the Dashboard and the health score, and can be turned on (#215). The app used to read only the workspace's own `.swiftlint.yml`, so such a rule could look on already, or stay off after Enable though Rule Audit counted its violations. Enable now lists it under `opt_in_rules`, which SwiftLint takes over the parent's list even for a rule that is on by default. Likewise, a rule the parent turns on shows as on, and turning it off lists it under `disabled_rules`. The previews of a repair and an import, Version History, Compare Configs and the git branch comparison count the pulled-in files too.
- A rule that `all` in `opt_in_rules` or `analyzer_rules` turns on shows as on, and turning it off lists it under `disabled_rules`. So does an opt-in rule under `analyzer_rules`, or an analyzer rule under `opt_in_rules`, which SwiftLint runs as well (#128, cases 1 to 3).
- The app refuses to turn a rule on or off when a `child_config` decides it, and names that file. SwiftLint reads it after the workspace's own, so the change would have done nothing.
- The app ignores a list such as `excluded` or `disabled_rules` when something in it isn't text, as SwiftLint does: an unquoted date (`2020-01-01`), an empty item, or `True` (#198). It used to apply the list, so Rule Audit left out files that `swiftlint lint` reports.
- Saving a configuration keeps a list SwiftLint ignores as it was, such as one with a number in it or with every entry commented out. A save used to remove the list from the file.
- Saving a configuration leaves a list written as one string (`excluded: Pods`) as it was. A save used to write it out as a list and drop a comment on its line, whatever it changed.
- A configuration with an empty path (`""`) in `included` or `excluded` can be saved again (#213). Every save failed with "Invalid path", whatever it changed, and so did a Rule Audit when a nested `.swiftlint.yml` had one. SwiftLint takes it for the configuration's own folder. The change summary and Compare Configs show it as `""`.
- The Config Map no longer shows an exclusion that SwiftLint drops because the configuration includes the same folder written another way, such as `./` for `.`.
- The Config Map no longer shows a rule as off when a config lists it under `analyzer_rules` and an earlier one, such as the root's for a nested config, disables it (#179). SwiftLint reads `analyzer_rules` as it does `opt_in_rules`, so the later config turns the rule back on. The rule now shows as "analyzer", set by that config.
- A setting written `True` or `~`, or an unquoted date, keeps its type in Rule Audit's copy and in a rule's settings when they are saved. It used to be written in quotes, and SwiftLint could then drop all of the rule's settings.
- Rule Audit ignores a `parent_config` or `child_config` that names a missing file, as `swiftlint lint` does. Its copy could hold a configuration from further up at that place, whose settings the audit then used for the wrong files.
- When the configuration excludes something, Rule Audit refuses a symlink loop in an `included` folder whose name ends in `.swift`, or that an `included` pattern with a stray `[` names: `swiftlint lint` crashes on it, and the audit used to show a count.
- When the configuration excludes something, Rule Audit no longer counts a symlink named like a Swift file that leads to another kind of file, which `swiftlint lint` skips.
- Rule Audit applies the `.swiftlint.yml` in the folder of a symlink that an `included` file is named through, as `swiftlint lint` does.
- For a workspace in `/tmp` or `/var`, Rule Audit no longer applies the settings of a `parent_config` in the folder above it to files in an outside folder that a symlink leads to (#210). `swiftlint lint` applies the workspace's own there
- Rule Audit and Impact Simulation no longer count violations for a rule when SwiftLint rejects the workspace's configuration and falls back to its defaults, where turning the rule on may change nothing (#217). They now show what SwiftLint rejects: configs that pull each other in, in a circle, with `parent_config` and `child_config`; a config with a second parent or child; `only_rules` beside `opt_in_rules` or `disabled_rules` in a config the workspace's own pulls in; settings for a rule under two of its names; or a `.swiftlint.yml` that isn't valid YAML. Two configs further up or down that name each other, as parent and child, are refused too where SwiftLint drops the configuration on some runs only
- Rule Audit and Impact Simulation no longer drop the configuration, and count the wrong files, when a `parent_config` and a `child_config` name missing files in the same folder (#216). `swiftlint lint` ignores the missing files and applies the rest
- Rule Audit and Impact Simulation no longer say "the change wasn't saved" when a nested `.swiftlint.yml` has `only_rules` beside `opt_in_rules` or `disabled_rules` (#260). They name the file SwiftLint stops on, and do so only when it applies to a file that is linted: such a nested file, or one that isn't valid YAML, in an excluded folder no longer keeps the workspace from being simulated. A nested file with settings for one rule under two names, or that isn't UTF-8 text, is named the same way
- Rule Audit no longer refuses a workspace whose configuration reaches beside it, where a `.swiftlint.yml` applies, and whose symlinks lead to folders with none above them
- Rule Audit no longer hangs on an `included` entry that climbs to the top of the disk.
- In the Explorer, a Rule Audit of a workspace in `/tmp` or `/var` reads `excluded` in its copy as `swiftlint lint` does in the workspace: the copy was read without the `/private` in front of its path.
- HTML reports include the code snippets that "Code snippets for each violation" offers. Files in the workspace were looked for in the wrong folder, so their snippets were left out without a message.
- In the sandboxed Explorer edition, Export in the export form opens a save window. The form used to fill in a path on the Desktop, where the sandbox doesn't let the app save, so exporting to it always failed.
- In Studio's export form, the output path's extension follows the chosen format. Choosing JSON or CSV used to leave the path ending in `.html`, and the report was saved under that name. A path with an extension of your own is left alone.
- Set Severity in the Rule Browser skips rules that are off (#150). It used to write settings for them, and SwiftLint then warned about those settings on every run. The preview names the rules that were skipped. If every selected rule is off, an alert says so instead.
- The Dashboard's "Enable Recommended Opt-In Rules" names the same rules each time for the same configuration: the first three that aren't on, in alphabetical order (#156). Which three it named could change each time the app started.
- The Violation Inspector says when a workspace's warnings reach `warning_threshold` (#171). `swiftlint lint` adds an error for it and fails, but the app dropped that error, and the Explorer's own lint never made it. A banner above the violations now shows SwiftLint's message. It isn't counted as a violation: it belongs to no file or rule
- A workspace whose last analysis found no violations still shows zero after a relaunch (#173). Rule Detail and the Dashboard said it hadn't been analyzed yet, until it was analyzed again. A workspace that an earlier version found clean needs one more analysis.
- The app no longer crashes in the half minute after launch when VoiceOver, or anything else that uses accessibility, reads the Rules list (#232). Rule names arrive one by one then, and macOS crashed when one of them moved its rule to another place in the list.
- The Rules list keeps showing which rules your configuration turns on (#234). It went back to SwiftLint's defaults as rules loaded after launch, after Reload Rules, and for a rule opened early, so Enable Rule and Disable Rule could be the wrong way round. It also follows the configuration when another workspace is opened, or a default configuration created, with the Rules screen up.
- Opening another workspace no longer lets a change made in the last one reach the wrong project (#236). A preview in the rule browser replaced the new workspace's whole `.swiftlint.yml` with the old one's, and an open rule's pane, Version History, Import, Version Check and Migration Assistant went on changing the old workspace. If a rule's edits, or a change being previewed on any of these screens, aren't saved, the app now asks first: Save, Don't Save or Cancel.
- Rule Detail follows changes made to the configuration elsewhere, and keeps the edits you haven't saved (#237, #239). An open rule went on showing its old state after it was changed in the rule list, and saving it then undid that change, or one made in a text editor. In the Explorer edition, saving a rule in one window threw away edits to it in another. Saving now keeps what changed elsewhere; if the rule has been turned off in the meantime, it stays off, and the app says that its settings can't be saved.
- Selecting another rule, or another screen, no longer throws away the edits you haven't saved (#241). Each rule keeps its edits until you save or discard them, and the rule list marks the rules that have some. Quitting now asks about unsaved changes, as opening another workspace does, and both count a value you are still typing over a setting. In the Explorer edition, a rule open in two windows shows the same edits in both.
- The rule list, the open rule and the Dashboard follow a `.swiftlint.yml` edited in another app as soon as you come back (#235). They used to keep the old on/off states, settings and counts until you left the screen and opened it again. The banner about a missing `.swiftlint.yml` also appears or goes when the file was deleted or created elsewhere. Edits you haven't saved are kept.

---

## [1.1.1] — 2026-05-01

### Changed
- `LintStudioUI` is now consumed as a remote SwiftPM dependency from `https://github.com/Joseph-Cursio/LintStudioUI.git` (pinned `from: "1.0.0"`) instead of a local path, decoupling the build from sibling-checkout layout

---

## [1.0.1] — 2026-03-06

### Fixed
- `ViolationStorage.database` changed from `nonisolated(unsafe) var` to `let`, preventing accidental mutation from outside the actor and eliminating a potential use-after-close race in `deinit`
- `WorkspaceAnalyzer.analyze()` is now properly cancellable: external calls to `cancelAnalysis()` and caller-side task cancellation both correctly cancel the in-flight analysis

---

## [1.0.0] — 2026-02-27

### Added
- Static analyzer warnings fully resolved across all production and test targets

### Fixed
- Xcode static analyzer warnings eliminated (retain cycles, redundant casts, unused results)
- SwiftLint violations brought to zero on all targets

---

## [1.0.0-beta.5] — 2026-02-26

### Added
- macOS-native UX: right-click context menus on rules and violations
- Dock badge showing active violation count
- macOS notification when workspace analysis completes
- Native menu bar items (Workspace, Analysis, Rules menus)
- Native toolbar with contextual actions in RuleBrowser and ViolationInspector
- `USER_GUIDE.md` — end-user walkthrough covering all 11 core workflows
- `COMPANION_GUIDE.md` and `REFERENCE.md` — in-depth documentation for advanced users
- UI tests covering all 11 USER_GUIDE workflows

### Changed
- Yams dependency upgraded from 5.4.0 → 6.2.1
- `ContentView` navigation refactored; resolved `SwiftUI.Section` name collision
- `HSplitView` (native AppKit-backed split view) replaces custom `HStack + DraggableDivider`
- Resizable panels in RuleBrowser and ViolationInspector with persisted divider positions
- `DraggableDivider` extracted as a reusable standalone component before HSplitView adoption

### Fixed
- Rule browser no longer appears empty on first load
- Newlines in rule detail descriptions are preserved
- Crash when selecting rules (HTML rendering replaced with pure SwiftUI `Text`)
- Excessive left margins caused by nested `NavigationSplitView`

---

## [1.0.0-beta.4] — 2026-02-14

### Added
- YAML configuration visual editor with field-level controls
- Bulk configuration operations (enable/disable rule sets by category)
- Configuration history with diff viewer and one-click revert
- Configuration comparison between two `.swiftlint.yml` files
- Phase 3 configuration features: import from external project, git-diff preview, migration assistant, SwiftLint version compatibility check
- `Simulate Impact` button now available for already-enabled rules (previously disabled-only)
- SwiftLint documentation attribution appended to each rule's description panel
- README with MIT license and open-source acknowledgements
- `CLAUDE.md` — guidance file for Claude Code AI assistant

### Changed
- `DefaultExclusions` unified across `WorkspaceAnalyzer` and `ImpactSimulator` — directory exclusion lists are no longer duplicated
- All deprecated `foregroundColor` calls replaced with `foregroundStyle`
- All deprecated `cornerRadius` calls replaced with `clipShape`
- All deprecated two-parameter `onChange` closures modernised to the new form
- `RuleBrowserView` now requires explicit dependency injection; fragile no-arg initialiser removed
- Swift 6.2 strict concurrency fully adopted in the test target (MainActor.run wrappers reduced from 1 013 → 925)

### Fixed
- `ImpactSimulator` no longer scans `.build/` and other excluded directories
- `WorkspaceManager` tests no longer flake due to stale `UserDefaults`
- `ConfigurationTemplateManagerTests` correctly handles uncovered project types
- Swift Concurrency gaps identified in audit (actor isolation, Sendable conformance)
- Rule detail panel text hidden behind the list column

---

## [1.0.0-beta.3] — 2026-01-31

### Added
- Xcode integration: open any violation directly in Xcode at the exact file and line via URL scheme
- Violation Inspector multi-select and scoped export (selected violations, current filter, or all)
- Rule Detail Panel improvements: conditional short-description display, enriched documentation parser
- Accessibility labels and traits on all interactive controls
- UI tests for Xcode integration and SwiftUI view stability
- Expanded CLI and UI test coverage

### Changed
- SwiftLint enabled on the test target with trailing-whitespace and trailing-newline rules
- SwiftLint complexity hotspots refactored to stay under cyclomatic complexity limits
- `waitForText` test helper moved to `@MainActor` for correct actor isolation
- Inline `// swiftlint:disable` suppressions replaced with proper structural fixes

### Fixed
- UI alerts suppressed during automated test runs
- Actor isolation gaps in test helpers resolved
- Line-length warnings cleared across production and test files
- UI test app termination stabilised (no zombie processes between test runs)

---

## [1.0.0-beta.2] — 2026-01-04

### Added
- Rules organised into collapsible categories in the Rule Browser sidebar
- Minimum width constraints on `NavigationSplitView` columns (window is now freely resizable)
- Rule text panel inside the Rule Browser detail area
- On-demand documentation fetching with local caching (avoids network hits on every launch)
- Exclusion path recommendation engine — suggests common `.build`, `Pods`, `Carthage` paths based on detected project type

### Changed
- `RuleBrowserView` layout enhanced with full detail pane
- Documentation for categories feature added to PRD

### Fixed
- Build errors from file-system synchronised group references in `project.pbxproj`
- Parallel test execution isolation (each test suite gets its own `UserDefaults` domain)

---

## [1.0.0-beta.1] — 2025-12-26

### Added
- **Rule Browser** — searchable, filterable list of all SwiftLint rules with master-detail split view
- **Rule Detail View** — full documentation, code examples, severity picker, parameter editor, YAML diff preview
- **Violation Inspector** — browse, filter, group, and suppress violations with SQLite persistence
- **Impact Simulator** — simulate violations for disabled rules; detect zero-violation rules automatically
- **YAML Configuration Engine** — safe `.swiftlint.yml` editing with comment preservation, atomic writes, and backup
- **Workspace Analyzer** — background analysis engine with incremental re-analysis on file changes
- **Onboarding Flow** — first-run wizard: SwiftLint detection, workspace selection, initial configuration
- **Workspace Manager** — open, validate, and persist recent workspaces
- Default `.swiftlint.yml` with recommended exclusions bundled with the app
- Swift 6 strict concurrency enabled (`SWIFT_STRICT_CONCURRENCY = complete`)
- Comprehensive UI tests for Rule Browser, Violation Inspector, and Onboarding workflows
- SQLite-backed `ViolationStorage` actor for thread-safe persistence
- `DependencyContainer` for service-level dependency injection throughout the app

### Changed
- Repository flattened from nested git-submodule layout to single-repo structure

### Fixed
- SQLite string binding and violation accumulation bugs
- Onboarding flow validation for edge-case workspace paths
- `generate-docs` script updated to include all rules (not just a subset)
- Source code warnings from Xcode 16 / Swift 6 compiler cleared

---

[Unreleased]: https://github.com/Joseph-Cursio/SwiftLintRuleStudio/compare/v1.3.0...HEAD
[1.3.0]: https://github.com/Joseph-Cursio/SwiftLintRuleStudio/compare/v1.2.1...v1.3.0
[1.0.0]: https://github.com/Joseph-Cursio/SwiftLintRuleStudio/compare/v1.0.0-beta.5...v1.0.0
[1.0.0-beta.5]: https://github.com/Joseph-Cursio/SwiftLintRuleStudio/compare/v1.0.0-beta.4...v1.0.0-beta.5
[1.0.0-beta.4]: https://github.com/Joseph-Cursio/SwiftLintRuleStudio/compare/v1.0.0-beta.3...v1.0.0-beta.4
[1.0.0-beta.3]: https://github.com/Joseph-Cursio/SwiftLintRuleStudio/compare/v1.0.0-beta.2...v1.0.0-beta.3
[1.0.0-beta.2]: https://github.com/Joseph-Cursio/SwiftLintRuleStudio/compare/v1.0.0-beta.1...v1.0.0-beta.2
[1.0.0-beta.1]: https://github.com/Joseph-Cursio/SwiftLintRuleStudio/releases/tag/v1.0.0-beta.1
