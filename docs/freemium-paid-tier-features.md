# Free app + RuleStudio Teams — what's free, what the paid product adds

**Decided 2026-12-03:** SwiftLint Rule Studio (and its App Store edition, Rule
Explorer for SwiftLint) is **free, always**: no in-app purchase, no sign-in, no
feature gate. Paid features ship as a **separate product, RuleStudio Teams**
([`SwiftLintRuleStudioTeam`](https://github.com/Joseph-Cursio/SwiftLintRuleStudioTeam)).
The free app never shows an upsell and never depends on a Teams subscription.

This document describes what stays free (§2, §7) and what Teams adds (§3), by
section letter. Code in the Teams repo cites these letters (§A–§H), so keep
them stable.

---

## Implementation status (2026-12-03)

The Teams client lives in a separate repo,
[`SwiftLintRuleStudioTeam`](https://github.com/Joseph-Cursio/SwiftLintRuleStudioTeam)
(Tuist + SwiftUI, proprietary, version 0.1.0, last commit 2026-10-09). It has
13 sidebar sections covering most of §A–§E, plus parts of §F and §G.

**Everything runs on sample data.** Every dataset sits behind a provider
protocol (`FleetDataProviding`, `StandardsDataProviding`, …), so real data can
drop in without UI changes. The client does **not** yet link the free app's
packages (`SwiftLintRuleStudioCore`, `SwiftLintInProcessBackend`), so it can't
read a repo or run SwiftLint, and it has no network code.

Legend: ✅ built (client, sample data) · ◐ partial · ○ UI-buildable, not yet
built · ⏳ needs the backend service (§5) · — Enterprise tier / not a UI surface.

| § | Feature | Teams section | Status |
|---|---|---|:-:|
| A | Team Standards Library | Standards | ✅ |
| A | Locked rules / required baseline | Standards | ✅ |
| A | Drift detection + Re-align (with preview) | Fleet | ✅ |
| A | Org-layer resolved-config inspector | — | ○ |
| B | Fleet dashboard | Fleet | ✅ |
| B | Cross-repo config comparison (+ normalize) | Compare | ✅ |
| B | Bulk apply | Standards | ✅ |
| B | Fleet-wide impact simulation | Simulate | ✅ |
| B | Nested-config drift audit | Audit | ✅ |
| C | Adoption & trend dashboards | Trends | ✅ |
| C | Compliance reports | Reports | ◐ Markdown export; no PDF or scheduled email |
| C | Hotspot reports | Hotspots | ✅ |
| C | Baseline burndown *(added since the first draft)* | Baselines | ✅ |
| D | Config change review (propose → approve) | Reviews | ✅ |
| D | Rule rationale / annotations | Standards | ✅ |
| D | Exemptions from locked rules *(added since the first draft)* | Exemptions | ✅ |
| D | Shared presets & templates | — | ○ |
| E | CI setup (GitHub/GitLab/Bitrise config generation) | Standards | ✅ the generated `.swiftlint.yml` is tested to load in SwiftLint |
| E | CI *sync* (automated config-sync PR/bot) | — | ⏳ |
| E | Chat notifications (Slack/Teams) | Alerts | ◐ live "firing now" preview; nothing is sent |
| E | PR annotations | — | ⏳ |
| E | Webhooks / API | — | ⏳ |
| F | New-repo wizard | (from Fleet) | ✅ three-step onboarding wizard |
| F | Fleet migration assistant | — | ○ |
| G | Audit log | Activity | ✅ read-only, derived from local data; not yet shared between people |
| G | SSO / RBAC / policy gate / on-prem | — | — |
| H | Support / SLA | — | — |

**Notes.** Verification per section is three-layered: unit (Swift Testing, logic
~95–100%), ViewInspector (pure view bodies in-process), and XCUITest (navigation
+ the re-align / approve / generate-CI flows). The client passes its own strict
SwiftLint. Remaining UI-buildable surfaces are the three marked ○; everything ⏳ /
— depends on the backend or is the Enterprise tier.

**Open items for the Teams product:**
- **Name.** The product is "RuleStudio Teams", but the client's display name is
  "Rule Studio Team" and its repo `SwiftLintRuleStudioTeam`. Align them before
  anything public names it.
- **Bundle ID.** The client uses `name.JosephCursio.SwiftLintRuleStudioTeam`;
  the free App Store edition uses the LLC's `com.GroovySoftwareLabs.…`. If the
  LLC sells Teams, change it before the first signed release.
- **Platform.** The client requires macOS 26.2; the free app supports macOS 14.
- **Real data.** See §5 for doing this locally before a backend exists.
- The Teams README still says ten sidebar sections; there are 13.

---

## 1. Guiding principle

> The free app must be a genuinely great tool for one developer on their own
> projects. RuleStudio Teams is **additive value for teams** — capabilities an
> individual literally does not need — not a crippled version of the free one.
> Keeping Teams a separate app makes this structural: there is nothing in the
> free app to lock.

Two failure modes to avoid:

1. **Crippling the individual** (e.g. "max 5 rules," "1 export per day," nagging
   upsell modals). This poisons word-of-mouth, which is the entire growth engine
   for a developer tool.
2. **Gating the obvious** (basic linting, rule browsing, editing one config).
   These are table stakes; gating them makes the app look hostile.

The clean dividing line is **cardinality and audience**:

| Dimension | Free app | RuleStudio Teams (Team / Enterprise) |
|---|---|---|
| Repos | one at a time | a *fleet* of repos |
| People | you | a team, with roles |
| Config | your local `.swiftlint.yml` | a shared, governed standard |
| Audience | the developer | also managers / leads / security |
| Runtime | local, offline | local **+** a synced team account |

Everything inherently **multi-repo, multi-person, governed, or reported-on** is
paid. Everything a solo dev needs to lint their own code well is free.

---

## 2. What stays free (the free app)

The full single-developer experience — and it should feel complete, not like a
demo:

- **Rule browser** — all rules, examples, before/after, search, filter by
  category/opt-in.
- **Config editor** — edit one `.swiftlint.yml` with live diff, atomic
  save + backup.
- **Live impact simulation** — "N of M files would change per rule" on one
  project (the existing RuleAudit / ImpactSimulator).
- **Config health analysis** — score, grade, and recommendations for one config
  (the existing `ConfigurationHealthAnalyzer`).
- **Conflict & autocorrect-safety advisories** — the proposed rule-conflict and
  unsafe-autocorrect warnings (see `proposal-rule-conflict-and-autocorrect-safety.md`).
  These are individually useful and build goodwill — keep them free.
- **Built-in presets + local custom presets.**
- **Single-report export** (HTML/CSV/JSON) for one project.
- **Git-branch config diff** for one repo.
- **Migration assistant** for one project (one SwiftLint version bump at a time).
- **Nested-config visibility** — the Config Tree (sparse map of every
  `.swiftlint.yml` in the repo), the per-folder resolved-config inspector
  ("what actually applies here, and from which layer"), editing any nested
  config, and the `Effective / This config only` mode toggle. This is
  *baseline correctness* for one repo, not a premium add-on — see
  `nested-config-visibility.md`.

Free is local and offline. No account required.

---

## 3. What RuleStudio Teams adds

Grouped by theme. Each entry describes the UI surface and *why it's team value*.
Build status for each is in the table at the top.

### A. Shared standards & config governance

The heart of Teams: a team defines **one canonical standard** and keeps
every repo aligned to it.

- **Team Standards Library.** A new top-level section listing the org's canonical
  configs ("iOS App Standard," "SwiftUI Package," "Strict"). Each shows an owner,
  description, version history, and a changelog. An individual edits one file; a
  team needs a *distributed, versioned source of truth*. Free app: local configs
  only.
- **Org-layer resolved-config inspector.** Shows the **resolved** config for a repo
  and *which org layer* contributed each rule/severity (org base → team → repo
  override), with the ability to manage those layers. Turns "why is this rule on?"
  from archaeology into a click.
  *Scope note:* this is the **cross-repo, org-standard** layer. The **within-repo
  nested-config** resolved view (a `Tests/.swiftlint.yml` relaxing one repo's own
  folders) is an individual-correctness concern and is **free** — see
  `nested-config-visibility.md`.
- **Locked rules / required baseline.** Admins mark certain rules and severities
  as **locked** (a developer can't disable them locally) or define a **required
  baseline** every repo must include. The config editor renders locked entries
  with a lock badge and explains the policy. This is the core "governance"
  primitive an individual has no use for.
- **Drift detection.** A per-repo indicator: "in sync with standard" vs "drifted
  (3 rules differ)," with a one-click **Re-align** that previews the impact before
  applying.

### B. Fleet / multi-repo

- **Fleet dashboard.** Add many repos; a grid showing each repo's config **health
  grade**, drift status, SwiftLint version, and violation count. Free is
  one-project-at-a-time; this is the multi-repo aggregate view a lead lives in.
- **Cross-repo config comparison.** Pick several repos and see a matrix of how
  their configs differ — surfacing accidental inconsistency — with a "normalize to
  standard" action.
- **Bulk apply.** Push a standard change to N repos at once, with a **per-repo
  impact preview** (files/rules affected) before committing, and a summary of what
  changed where.
- **Fleet-wide impact simulation.** "If we enable rule X org-wide: 1,240 files
  across 18 repos would change," ranked by repo/team — so leads can scope a
  rollout. The free impact simulator answers this for *one* project; the paid one
  answers it for the *org*.
- **Nested-config drift audit.** "Show me every folder, in every repo, whose
  nested `.swiftlint.yml` *relaxes* the org standard" — surfacing where the
  baseline is quietly weakened (a security/lead question). Within-repo nested
  visibility is free; auditing it *across the fleet against a standard* is the
  team feature. See `nested-config-visibility.md`.

### C. Reporting & dashboards (manager-facing)

- **Adoption & trend dashboards.** Charts of rule coverage, health-grade
  trajectory, and violation trends **over time** (requires stored history → a
  backend). The free app shows a point-in-time snapshot; Teams shows the curve.
- **Compliance reports.** "16 of 18 repos meet the baseline" with owners and the
  specific gaps; exportable to PDF and schedulable as a recurring email. This is a
  management/security artifact an individual never produces.
- **Hotspot reports.** Which repos/files carry the most violations, where to focus
  cleanup effort.
- **Baseline burndown.** When a repo adopts a locked rule it can't fix overnight,
  it grandfathers the existing violations into a baseline (SwiftLint's
  `--baseline`): new violations fail CI, old ones are tracked as debt. The view
  shows that debt burning down, e.g. "61% through remediation, cleared by
  mid-August at the current pace." *(Added in the Teams client after the first
  draft of this doc.)*

### D. Collaboration & workflow

- **Config change review.** Propose a standard change, request review, approve —
  a "pull request for the config," inside the app, with an audit trail of who
  changed what and **why**. Individuals just edit and save; teams need
  proposal → review → approval.
- **Rule rationale / annotations.** Attach team-authored notes to a rule
  explaining the org's reason for enabling/disabling it — institutional knowledge
  that survives turnover. Shared across the team; the free app has no one to
  share with.
- **Exemptions (waivers).** The approved way out of a locked rule: a time-limited
  exemption for one repo and one rule, with a reason, reviewed like a config
  change. While active it suppresses the compliance gap; when it expires the gap
  comes back, so relief can't quietly become permanent. Locking without this
  pushes teams to work around the lock. *(Added in the Teams client after the
  first draft of this doc.)*
- **Shared presets & templates.** Publish custom presets to the team library
  (the free app has built-in + local-only custom presets).

### E. CI/CD & integrations

- **CI setup & sync.** Generate GitHub Actions / GitLab CI / Bitrise steps that
  enforce the standard, and keep each repo's config in sync with the org standard
  via an automated PR/bot.
- **PR annotations.** Post SwiftLint findings as inline review comments on
  GitHub/GitLab PRs (the app drives the integration).
- **Chat notifications.** Slack/Teams alerts when a repo drifts from the standard
  or a health grade drops below threshold.
- **Webhooks / API.** Programmatic access for custom CI.

### F. Onboarding & scale

- **New-repo wizard.** One click applies the org standard to a fresh repo —
  config, sensible excludes, and CI — so a new project is compliant from commit 1.
- **Fleet migration assistant.** Bulk-migrate many repos to a new SwiftLint
  version or a new standard, with per-repo compatibility checks (the existing
  `MigrationAssistant` / `VersionCompatibilityChecker`, scaled from one repo to
  many).

### G. Enterprise controls (a distinct top tier)

- **SSO / SAML** for the team account.
- **Role-based access** — admins (own the standard) vs contributors (propose
  changes) vs viewers (dashboards only).
- **Audit log** — every config change, who/when/why, for SOC2-style compliance.
  The Teams client already has a local, read-only version (the Activity
  section); a log shared across people needs the backend.
- **Policy enforcement gate** — block merges that don't meet the baseline (via the
  CI integration).
- **On-prem / self-hosted** backend option.

### H. Support (not UI, but part of the paid value)

Priority support, onboarding/training, and an SLA.

---

## 4. Suggested packaging

Two products, and three columns. The free app is one product; RuleStudio Teams
is the other, sold in a Team and an Enterprise plan. A Teams customer still uses
the free app for single-project work, so Teams doesn't need to repeat it.

| | **Free app** (Studio / Explorer) | **Teams: Team plan** | **Teams: Enterprise plan** |
|---|:-:|:-:|:-:|
| Full single-project experience | ✅ | (via the free app) | (via the free app) |
| Within-repo nested-config visibility (Config Tree + resolved inspector) | ✅ | (via the free app) | (via the free app) |
| Team Standards Library + locked rules + exemptions | — | ✅ | ✅ |
| Fleet dashboard + bulk apply + cross-repo | — | ✅ | ✅ |
| Fleet nested-config drift audit | — | ✅ | ✅ |
| Trend dashboards + compliance reports + baseline burndown | — | ✅ | ✅ |
| Config review/approval + rule rationale | — | ✅ | ✅ |
| CI/PR/chat integrations | — | ✅ | ✅ |
| Local activity log | — | ✅ | ✅ |
| SSO / RBAC / shared audit log / policy gate | — | — | ✅ |
| On-prem | — | — | ✅ |
| Support | community | priority | SLA |

The split on nested configs is deliberate: seeing and editing the nested
`.swiftlint.yml` layers *within one repo* is **baseline correctness** and free
(the tool gives wrong answers without it); auditing nested-config drift *across a
fleet against an org standard* is a team/compliance capability and paid. See
`nested-config-visibility.md`.

Billing is **per-seat** (or per-repo) for the Team plan; **custom/contract** for
Enterprise. Billing lives entirely in Teams; the free app has none.

---

## 5. Architecture implications (worth flagging early)

Many Teams features are inherently **multi-user and stateful** — a shared
standard, review workflow, shared audit log, integrations — which a local-only
app cannot provide alone. Teams implies:

- A **team account + backend service** (the standard library, history, audit log,
  webhooks live server-side and sync to the Teams app).
- The **free app stays fully local and offline** — no account, no network. Teams
  being a separate app keeps it that way: no sign-in screen, licensing code or
  network entitlement ever enters the free app.

**Local first, before the backend.** Several Teams features don't need a server
at all if the Teams app links the free app's packages (`SwiftLintRuleStudioCore`,
`SwiftLintInProcessBackend`) and scans repos already cloned on the user's Mac:

| Can run locally | Needs the backend |
|---|---|
| Fleet dashboard, cross-repo compare, nested-config audit | Config change review between people |
| Fleet-wide impact simulation | Shared audit log |
| Compliance and hotspot reports | Chat notifications, webhooks, PR annotations |
| Trends and baseline burndown (from local snapshots) | CI sync bot |
| CI config generation (already real) | SSO / RBAC |

That would turn the sample-data client into a tool a lead can use on real repos
with no server, and the backend can follow one theme at a time (Standards
Library sync → Reviews → Integrations → Enterprise).

## 6. Licensing (brief)

- **The free app has no licensing.** No sign-in, no feature flags, no upsell. It
  never checks for a Teams subscription.
- **Teams is licensed on its own**, as a separate app, per seat or per repo.
- **A lapsed Teams subscription never affects the free app.** Teams features become
  read-only or hidden in Teams. The configs a team saved are plain
  `.swiftlint.yml` files in their repos, so nothing is held hostage.
- Don't nag or set artificial per-action limits in Teams either; charge for
  capabilities a team needs.

## 7. What stays free forever

Not a gating policy any more: the free app has no gates. This list says what
must stay in the free app and must not move into Teams:

- Linting, rule browsing, and editing **one** config.
- Single-project impact simulation, health analysis, and the conflict /
  autocorrect-safety advisories.
- Built-in presets and single-report export.
- **Within-repo nested-config visibility** — the Config Tree, the per-folder
  resolved-config inspector, editing any nested `.swiftlint.yml`, and the
  `Effective / This config only` toggle. This is not a premium add-on but
  *baseline correctness*: without it the tool over-reports violations in any
  folder a nested config relaxes (see `nested-config-visibility.md`). Moving it into Teams
  would mean charging to make the tool correct — exactly the kind of move that
  poisons word-of-mouth.

These are the features that earn the word-of-mouth that fills the top of the
funnel. Teams monetizes the moment that single developer becomes "we, the
team, need everyone aligned" — which is exactly when a budget appears.
