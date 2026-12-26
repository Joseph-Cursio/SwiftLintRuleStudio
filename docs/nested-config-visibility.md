# Nested `.swiftlint.yml` configs are invisible — and the GUI diverges from reality

## The hypothesis (confirmed, and worse than expected)

> "Individual folders can contain different YAML files… SwiftLint actually uses
> the folder-specific rules, but this GUI totally hides that this is happening."

**Correct.** SwiftLint supports **nested configurations**: a `.swiftlint.yml` in a
subdirectory is merged with the root config, and applies to files under that
directory — down to the next nested config, which takes its place there. The
classic use case is relaxing rules for tests — e.g. *"all tests should be able to
`try!`/force-unwrap freely"* (the Jon Reid pattern): a `Tests/.swiftlint.yml` that
disables `force_try` / `force_unwrapping` so you never think about it in test
code.

But it's worse than "hidden." The GUI runs SwiftLint with **`--config <root>`**,
and **`--config` disables nested configuration**. So the GUI doesn't just fail to
show nested configs — it produces results that **don't match what the developer
actually gets**.

### Empirical proof

A project with a root config (force_unwrapping on) and a nested
`Tests/.swiftlint.yml` (force_unwrapping off), with a force-unwrap in both
`Sources/` and `Tests/`:

```
A) `swiftlint lint`                       (no --config → what the dev / CI sees)
   Sources/Prod.swift  → force_unwrapping ⚠️
   Tests/Test.swift    → (clean — nested config disabled it)

B) `swiftlint lint --config .swiftlint.yml`   (what the GUI runs)
   Sources/Prod.swift  → force_unwrapping ⚠️
   Tests/Test.swift    → force_unwrapping ⚠️   ← FALSE POSITIVE
```

The GUI over-reports: it shows violations in `Tests/` that the developer never
sees, because it ignored the nested config that relaxes them.

## Where this lives in the code

- `SwiftLintCLIActor+Environment.buildLintArguments` builds
  `["lint", "--reporter", "json"]` and, when a config path exists, appends
  `["--config", configPath.path]` — forcing the single root config.
- `WorkspaceManager+Config` resolves the config as
  `workspace.path/.swiftlint.yml` — **only the root**. Nothing walks the tree
  for nested `.swiftlint.yml` files.
- Consequently the **config editor**, **impact simulation / RuleAudit**, and
  **config health analysis** all operate on the root config alone.

## Why it matters

1. **Wrong answers.** Impact simulation ("N files would change per rule") and the
   violation/health views are computed against root-only, so for any folder with a
   relaxing nested config the GUI **over-reports**. The headline promise —
   *"see exactly what SwiftLint will do to your code"* — is broken precisely where
   nested configs are used.
2. **Silent overrides in the editor.** A developer edits the root config in the
   GUI, saves, and is unaware that `Tests/.swiftlint.yml` (or `Sources/Legacy/…`)
   silently overrides their change for those files. The GUI gives no hint the
   nested file exists.
3. **Trust.** A tool that disagrees with the CLI/CI it wraps loses credibility
   fast — especially for the exact users sophisticated enough to use nested
   configs.

---

## Ideas to surface it

Ordered roughly cheapest/most-correctness-critical first.

### 1. Fix the execution so results match reality (correctness, not just UI)

The most important fix. Options:

- **Stop forcing `--config` for whole-project analysis.** Run `swiftlint lint`
  rooted at the workspace so SwiftLint applies nested configs the way the dev/CI
  does. (Keep `--config` only for explicit single-config previews.)
- Or offer **two explicit modes**, clearly labeled:
  - **"Effective (nested)"** — what SwiftLint actually does, nested configs
    applied. *Default.*
  - **"This config only"** — root config in isolation (today's behavior), for
    reasoning about one file.

Without this, every UI improvement below still shows numbers that don't match the
CLI.

### 2. Discover the config tree

Walk the workspace for **all** `.swiftlint.yml` files (excluding build dirs).
Build a tree: root + each nested config, with the rules each one adds/disables.

### 3. "Config Tree" view

A panel/sidebar showing the hierarchy:

```
.swiftlint.yml                (root — 42 rules)
├─ Tests/.swiftlint.yml       (disables 2: force_try, force_unwrapping)
├─ Sources/Legacy/.swiftlint.yml (disables 1: line_length)
└─ Generated/.swiftlint.yml   (excluded)
```

Each nested node badges *what it changes relative to the root config it merges
onto* and is **clickable to edit** — so nested configs are first-class, not
invisible. The config editor should let you choose *which* `.swiftlint.yml`
you're editing, not silently assume root.

### 4. Per-folder / per-file "resolved config" inspector

Pick a folder (or file) → see the **effective merged config** that applies there
(the root config merged with the nearest nested config at or above this folder),
with each rule annotated by *which layer set it*. This answers "what rules
actually apply to my test files?" directly — and is the within-repo analogue of
the resolved-config inspector.

### 5. Override / drift warnings

When a nested config disables rules the root enables, surface it:
*"`Tests/` relaxes 2 rules from the project standard."* For a single dev this is
informational; it becomes a governance signal at team scale (see freemium note).

### 6. First-run awareness hint

When nested configs are detected on opening a workspace, a one-time note:
*"This project uses nested SwiftLint configs — linting differs by folder. View the
config tree."* So the feature is discoverable rather than buried.

---

## Config Tree — design (sparse tree + resolved inspector)

### The trap to avoid

For ~99% of folders, having **no `.swiftlint.yml` is the normal, healthy state** —
the folder still inherits the full effective config from its ancestors. So the
design must never let "no config file" read as "no rules / not covered," which is
the opposite of true. Optimize not for *"shows that no file exists"* but for
*"every folder unambiguously shows its **effective** config and **why**."*

### Three states to disambiguate (not two)

| State | Meaning | Treatment |
|---|---|---|
| **Defines** | has `.swiftlint.yml` | solid doc icon + "what it changes" badge (`−2 disables`) — the layering points worth attention |
| **Inherits** | no config file | explicit, calm label **"Inherits from `<ancestor>`"** — never a blank or warning |
| **Excluded** | matched by `excluded:` | "Excluded — not linted" (a *real* no-rules state, distinct from inherits) |

Edge: a config file that exists but changes nothing → "Config present, no rule
changes" (often an accidental leftover).

### Structural choice: sparse tree + inspector (do both, split by job)

- **Config Tree = sparse.** Show *only* config-bearing folders (+ excluded). It's
  the at-a-glance "where does linting differ?" map, and it stays small even in big
  repos. Config-less folders simply aren't nodes here — there's nothing to
  misrepresent.
- **Resolved-config inspector = any folder.** Pick *any* folder/file (path picker,
  drag-drop, or "Inspect this folder"); it shows the effective merged config — and
  states the inheritance outright when the folder has no config of its own. This
  is where you go to ask "is `Sources/Feature/` covered?", and the answer is
  explicit.

### Layout sketch

A "Config Map" surface — sparse tree on the left, resolved inspector on the right:

```
┌─ Config Map ───────────────────────────────────────────────────────────────┐
│ Mode: ( Effective / nested ▾ )          Inspect folder…        [+ Add config]│
├───────────────────────────┬─────────────────────────────────────────────────┤
│ CONFIG TREE  (sparse)     │  RESOLVED CONFIG — Tests/                        │
│                           │  Applies to .swift files under Tests/            │
│ 📄 .swiftlint.yml   root  │  Layer chain:  root  ▸  Tests/.swiftlint.yml     │
│    42 rules               │  ───────────────────────────────────────────────│
│  ├ 📄 Tests/        ◀──┐  │  Rule               State       Set by           │
│  │   −2 disables       │  │  force_unwrapping   ✗ off       Tests  (was ⚠️)  │
│  ├ 📄 Sources/Legacy/  │  │  force_try          ✗ off       Tests             │
│  │   −1 disable        │  │  line_length 120    ⚠️ warning  root              │
│  └ ⛔ Generated/       │  │  type_body_length   ⚠️ warning  root              │
│      excluded          │  │  … 40 more inherited from root                   │
│                        │  │                                                  │
│  ─ legend ─            │  │  [ Edit Tests/.swiftlint.yml ]   [ Diff vs root ]│
│  📄 defines  ⛔ excluded│  │                                                  │
└───────────────────────────┴─────────────────────────────────────────────────┘
```

When you **inspect a folder that has no config** (the user's concern), the right
pane is explicit rather than blank:

```
┌─ RESOLVED CONFIG — Sources/Feature/ ──────────────────────────────────────┐
│ ⓘ  No config file in this folder — it inherits the root config.           │
│     Layer chain:  root  (nothing overrides here)                           │
│ ───────────────────────────────────────────────────────────────────────  │
│ 42 rules apply, all from root.                          [ + Add config here ]│
└───────────────────────────────────────────────────────────────────────────┘
```

So "no config" is shown as a clear *inherits* state with the source and the
"42 rules apply" reassurance — and an **Add config here** affordance makes it
actionable, not just informational.

### Details worth deciding now

- **Mode selector** (`Effective / nested` vs `This config only`) lives at the top
  and drives both panes — tying the correctness fix (#1) to the visualization.
- **Irrelevance filter:** never surface folders with neither a config nor any
  Swift files.
- **Accessibility:** the defines/inherits/excluded distinction must be a text
  label (VoiceOver: "Tests, defines config, disables 2"), not just color/dim.
- **Root is special:** mark the root node distinctly — it's the base every other
  layer merges onto.

## Resolved-config merge logic (the engine behind the inspector)

The inspector's "what applies here, set by which layer" depends on replicating
SwiftLint's nested-merge semantics exactly. These are **not** uniform — different
keys override, accumulate, or are ignored. The table below is grounded in
SwiftLint 0.5x behavior, verified empirically (a root config + a nested override,
linted both ways):

| Config key | Nested-merge behavior | Implication for the inspector |
|---|---|---|
| **Which nested configs apply** | SwiftLint merges the root config with the **nearest** nested `.swiftlint.yml` at or above a file's folder, and with no other. A config in a folder between the two is **passed over**: with `Sub/.swiftlint.yml` disabling `empty_count` the root opts in, a file in `Sub/Deeper/` beside a `Sub/Deeper/.swiftlint.yml` still runs `empty_count` (verified against the linked SwiftLint, 0.65.0). SwiftLint also passes over a nested config the root pulls in with `parent_config`/`child_config`: it is already part of the root configuration, in every folder, merged from the furthest parent down to the last child | The layer chain is the root — with the configs it pulls in, in that order — ▸ nearest. Name the configs passed over ("`Sub` doesn't apply here"), and in the Config Tree mark a config nested inside another as replacing it, unless the root pulls that one in. A config the root pulls in from outside the workspace, under another name, or by URL is a layer of the root's too, named by its path from the workspace (`../../.swiftlint.yml`) or its URL. A remote config reads as the copy SwiftLint keeps in the workspace (`.swiftlint/RemoteConfigCache/v1/`), refreshed each time it lints; until SwiftLint has fetched it, it contributes nothing. Such a config has no folder in the Config Tree, so the root's row names it ("pulls in `../../.swiftlint.yml`"), and the inspector says when one can't be read |
| **A root config, or one it pulls in, that SwiftLint can't read** | SwiftLint drops the **whole** root configuration, not only that file, and falls back to its defaults with a warning, `excluded` and `included` too. Nested configs still apply, onto the defaults, and one the root pulls in is then an ordinary nested config. That goes for a file that can't be opened or isn't YAML; YAML with no mapping in it, such as a list, reads as an empty config (verified against the CLI, 0.65.1) | Keep the root's layers in the chain, marked "not in effect", and name the file. Show none of their settings |
| **A root configuration SwiftLint refuses** | The same happens with files it can read, when the root config and those it pulls in don't form a line (a cycle, a second parent or a second child, counting a reference to a file that isn't there), when one of them has `only_rules` beside `opt_in_rules` or `disabled_rules` or sets up one rule under two of its names, and when a remote config names a local one (verified against the CLI, 0.65.1). In a workspace under `/private`, such as one in `/tmp`, or opened through a symlink, SwiftLint then takes the root config for a nested one: with nothing wrong in the root config itself, it applies it after all, onto the defaults and without `parent_config`, `child_config`, `excluded`, `included` and the keys about the whole run, such as `strict` and `reporter`, except in a folder with a config of its own; otherwise it stops with an error. Two local configs that name each other as parent and child are fine, except in some chains, which SwiftLint refuses on some runs only; two remote ones it refuses on some runs or on all (see `ConfigReferenceGraph`). The SwiftLint built into the Explorer takes all of these every time, except two remote ones where the first is named from another folder than the one it runs in | The same, with the reason in place of the file. Where it happens on some runs only, show the settings, and a notice. Under `/private` and through a symlink, show the root config as in effect outside those folders, for this row and the one above, without its `excluded` and `included`, and say so |
| **Rule configuration** (severity, params — `line_length: {warning: 120}`, etc.) | **Child overrides** the parent for that rule | "Set by: `<nearest layer that sets it>`"; show the overridden value + what it was. Settings don't turn a rule on: an opt-in or analyzer rule that no list names is "off (not opted in)" |
| **`only_rules`** (whitelist) | **Child replaces** the active rule set for that subtree: the whitelist is the child's `only_rules` ∪ `analyzer_rules`, and the parent's whitelist or disabled/opt-in sets no longer count. A child **without** `only_rules` beneath one **edits** it (`RulesWrapper.mergeDefaultMode`): `only = (childOptIn ∪ childAnalyzer ∪ parentOnly) − childDisabled`. An empty `only_rules: []` is no whitelist | A child `only_rules` is a hard reset — show "only N rules run here," not the inherited 42. List each whitelisted rule with the layer that added it, and a child's removals as "off (disabled)" set by that child |
| **`disabled_rules` / `opt_in_rules`** | **Accumulate** — child adds to / removes from the inherited sets. Beneath an `only_rules` layer they edit the whitelist instead (row above) | `effectiveDisabled = parentDisabled − (childOptIn ∪ childAnalyzer) + childDisabled` (and symmetrically for opt-in). `all` in `opt_in_rules` or `analyzer_rules` is replaced by every rule of that kind (in `analyzer_rules`, in place of the other entries) before anything merges; in `disabled_rules`, or beside `only_rules`, it names nothing. So the inspector needs SwiftLint's rules as well as the YAML |
| **`custom_rules`** | Merge by name; child overrides a same-named custom rule | Beneath an `only_rules`, SwiftLint goes by the name of each custom rule: list each that runs with the layer that turned it on, and `custom_rules` as on while one does. One whose settings SwiftLint can't use (no `regex` or one that doesn't compile, an unknown `severity`) is as good as not defined: "off (invalid settings)" |
| **`analyzer_rules`** | Like opt-in, accumulate, and turn back on a rule a shallower layer disables, unless the same layer also disables it. In `only_rules` mode SwiftLint folds them into the whitelist: the declaring layer's, and a deeper layer's unless it also disables them | An analyzer rule runs only under `swiftlint analyze`; an opt-in or default rule listed here runs under `swiftlint lint` too |
| **`excluded` / `included`** | ⚠️ **Nested values are IGNORED — only the root configuration's apply**: the root config's and those of the configs it pulls in, merged from the furthest parent down: a config's `excluded` drops an earlier `included` of the same path and its `included` an earlier `excluded`, then its own entries are added. Each entry is read relative to the folder of the config that writes it (a remote config's: the folder of the config that pulled it in). One that starts with `${PWD}` is read from the folder SwiftLint runs in, the workspace, whichever config writes it | **Surface nested values as a warning** (see below). Show each entry as a path from the workspace (`../../Pods`), with the config that wrote it |
| **`reporter`, `swiftlint_version`, run-level keys** | Taken from the root/main config only. `reporter` comes from the **first** config of the root configuration alone: with a `parent_config`, the furthest parent's, or SwiftLint's default `xcode` where it names none — the root config's own `reporter` is ignored (verified against the linked SwiftLint, 0.65.0) | Don't show as per-folder; they're global |

### The `excluded` trap (call it out explicitly)

Because nested `excluded`/`included` are ignored, a developer who writes
`Tests/.swiftlint.yml` with `excluded: [Generated.swift]` gets **nothing** — the
file is still linted. This is a common, silent mistake. The inspector/Config Tree
should detect a nested config that sets `excluded`/`included` and flag it:

> *"`excluded` in a nested config has no effect — SwiftLint only honors it in the
> root config. Move these paths to the root `.swiftlint.yml`."*

### Two ways to compute the resolved config — and why to do both

1. **Reimplement the merge** (per the table) to drive the UI: fast, lets you
   attribute each rule to its layer ("Set by: Tests/"), and works offline. This is
   what the inspector renders.
2. **Trust SwiftLint as the source of truth.** The merge rules drift across
   SwiftLint versions, and the whole point of this work is that *the GUI must match
   the CLI*. So back the reimplementation with a **verification harness**: for the
   active config tree, lint a set of probe snippets (or the real files) and confirm
   the rules the inspector claims are active match what SwiftLint actually reports.
   Any divergence is a bug surfaced loudly — not a silent wrong answer like today.

The reimplementation is the UX; SwiftLint is the oracle. Never ship a resolved
view that hasn't been reconciled against an actual lint of that subtree.

### Layer attribution

For each rule in the resolved view, walk the layer chain — **the root, then the
nearest nested config** — and record the *last* layer that set its state
(enabled/disabled/severity/params). That layer is the "Set by" attribution, and
the diff ("was ⚠️ warning at root → off at Tests/") is the previous layer's value.
For `only_rules`, each whitelisted rule is attributed to the layer that added it:
the declaring layer for its own `only_rules` and `analyzer_rules`, or a deeper
layer whose `opt_in_rules` or `analyzer_rules` added it. The "only N rules run
here" notice names the declaring layer.

## Impact on the freemium tiers (this revises `freemium-paid-tier-features.md`)

The freemium doc listed a **"resolved-config inspector (layering)"** under the
**paid** governance tier. That conflated two different kinds of layering:

- **Within-repo nested configs** (folder-level `.swiftlint.yml` in *one* repo) —
  this is an **individual** concern. Jon Reid relaxing his own tests is a solo
  developer on a single project. **This must be FREE.** It's not a premium
  feature; it's *baseline correctness*: the free tool currently gives wrong
  answers, and items #1–#4 above fix that.
- **Cross-repo / org config standards** (an org base config layered into many
  repos via `--config` chains, central standard, locked rules) — this is the
  **team** concern that stays **paid**.

### Concrete revision

| Capability | Tier |
|---|---|
| Execution respects nested configs (correctness fix) | **Free** |
| Config Tree view + edit any nested `.swiftlint.yml` | **Free** |
| Per-folder resolved-config inspector | **Free** |
| Within-repo override/drift hints | **Free** |
| Org standard library + locked rules + cross-repo layering | Paid |
| **Fleet nested-config audit** — "which folders in which repos relax the standard?" | **Paid** (new) |

So nested configs both **subtract** from and **add** to the paid plan:

- *Subtract:* the within-repo resolved-config view moves to free (it's
  correctness, and it's a single-dev feature).
- *Add (new paid idea):* once teams have a standard, **auditing nested-config
  drift across the fleet** — surfacing every folder, in every repo, that quietly
  weakens the org standard — is a genuinely team/compliance feature worth paying
  for. "Show me everywhere our standard is being relaxed" is a security/lead
  question, not an individual one.

## Recommendation

Treat #1 (execution respects nested configs) as a **correctness bug to fix in the
free tier**, then build the Config Tree (#2–#3) and resolved-config inspector (#4)
as free features. Fold the fleet-wide nested-config audit into the paid plan as a
new governance capability, and update `freemium-paid-tier-features.md` to split
"within-repo nesting (free)" from "cross-repo org layering (paid)."
