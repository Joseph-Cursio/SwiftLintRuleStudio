# Launch checklist: Mac App Store, then a Swift Forums Showcase post

> Status as of 2026-12-03. Items marked ✅ were checked in the project files on that date.
> `SUBMISSION_CHECKLIST.md` keeps the general App Store reference; this file tracks where this project actually stands.

**The plan:** submit the sandboxed **Explorer** edition to the Mac App Store in December. Post in the Showcase in
January, pointing at a new release that has a download. The rest depended on three decisions, all made on 2026-12-03:

1. ✅ **What the forum post links to: decided 2026-12-03, App Store first.** The one Showcase post waits for App
   Store approval and links to the listing, plus the GitHub source. A notarized Studio DMG is optional and can come
   later. It doesn't block the post.
2. ✅ **Explorer version: decided 2026-12-03, `1.0`.** It's a new product on the App Store, so its numbering is
   separate from Studio's. `MARKETING_VERSION` is set to `1.0` on the Explorer target. Studio and the test targets stay
   at `1.2.1` until the next Studio release (`1.3.0`).
3. ✅ **Pricing: decided 2026-12-03. Studio and Explorer are always free.** Paid features go in a separate product,
   **RuleStudio Teams**. Say this plainly in the listing and the post: the app is free with no in-app purchase or
   paywall, and a paid team product is planned separately.

---

## Part 1: Mac App Store (Rule Explorer for SwiftLint)

### Already in place

- ✅ Explorer target: team `7KV63K8WPF`, automatic signing, bundle ID `com.GroovySoftwareLabs.SwiftLintRuleExplorer`
- ✅ App Sandbox on; user-selected files read/write; network, camera and other resources off
- ✅ Hardened Runtime on
- ✅ `ITSAppUsesNonExemptEncryption = NO` (answers the export-compliance question on every upload)
- ✅ `LSApplicationCategoryType = public.app-category.developer-tools`
- ✅ `PrivacyInfo.xcprivacy` declares the UserDefaults and file-timestamp API reasons
- ✅ Copyright string: "© 2026 Groovy Software Labs LLC"
- ✅ `Credits.rtf` (open-source acknowledgements) and display name "Rule Explorer for SwiftLint"
- ✅ Deployment target macOS 14.0
- ✅ Linting runs in process (`SwiftLintInProcessBackend`), with no external `swiftlint` binary

### Build and verify

- ✅ Explorer `MARKETING_VERSION` set to `1.0`
- [ ] Bump the Explorer's `CURRENT_PROJECT_VERSION` (now `3`) before each upload. It must go up every time.
- [ ] Check that the **app icon** shows in an archived build. `Assets.xcassets` has no `AppIcon` set, so the icon has to
      come from `AppIcon.icon`; confirm that file is a member of the Explorer target.
- [ ] **Run the real sandbox by hand** (package tests can't cover it): open a workspace, quit, relaunch, and confirm the
      security-scoped bookmark still resolves and the workspace opens without a new prompt. Do this in a signed archive or
      TestFlight build, not a debug run.
- [ ] Walk through onboarding in the Explorer and confirm nothing tells the user to install the SwiftLint CLI or
      Homebrew. App Review rejects a Mac app that needs another app installed to work (guideline 2.4.5).
- [ ] Check that features Explorer can't run (analyzer and SourceKit rules) say "Can't be measured here" rather than
      failing, since a reviewer will click around.
- [ ] Run the four test suites (see `CLAUDE.md`) on the commit you archive.

### App Store Connect

- [ ] Confirm the App ID is registered (automatic signing usually does this on the first archive).
- [ ] Create the app record and reserve the name "Rule Explorer for SwiftLint". The "for SwiftLint" form says what it
      works with; don't use SwiftLint's logo.
- [ ] SKU, primary language, category **Developer Tools**
- [ ] Price: **Free**, with no in-app purchases. Availability: all regions, unless you have a reason to limit them.
- [ ] Age rating questionnaire (expect 4+)
- [ ] App Privacy label: **Data Not Collected** (no network entitlement, no analytics)

### Required URLs (neither exists yet)

- [ ] **Privacy Policy URL.** GitHub Pages is off for the repo, so either turn it on and add a one-page policy ("collects
      no data, makes no network connections, keeps files on your Mac") or host it elsewhere.
- [ ] **Support URL.** A Pages page with a contact address and a link to GitHub Issues works.
- [ ] Marketing URL (optional): the README or the Pages site

### Listing assets and text

- [ ] **Screenshots** at 2880×1800 (or 2560×1600, 1440×900, 1280×800), 3 to 5 of them: Rule Audit results, Rule Browser
      with detail, YAML diff preview, Config Map. Use a real open-source project so the counts look real. The README
      and the forum post can reuse them.
- [ ] Subtitle (30 characters), e.g. "Explore and tune SwiftLint rules"
- [ ] Description: lead with the Rule Audit, then browsing, safe YAML edits with diffs and backups, and nested configs
- [ ] Keywords (100 characters): swiftlint, lint, swift, code quality, static analysis, yaml, xcode…
- [ ] Promotional text (can change without a new build)
- [ ] **Reviewer notes:** how to test in a minute ("Choose File > Open, pick any folder with Swift files and a
      `.swiftlint.yml`, then run Rule Audit"). Link a small public sample repo, or attach a zipped sample project, so the
      reviewer doesn't need their own.

### Ship

- [ ] Archive → Organizer → Distribute App → App Store Connect
- [ ] TestFlight for Mac: install it on a clean user account and repeat the sandbox check above
- [ ] Submit for review. **Aim for mid-December**, so a rejection and resubmission still fit before a January post.
- [ ] After approval, choose manual release if you want the launch to match the forum post.

---

## Part 2: Swift Forums Showcase post

### Before posting

**A download:**
- [ ] **The App Store listing is live** (Part 1 approved and released). Don't post until it is.
- [ ] *(Optional, not blocking)* A notarized **Studio** DMG: set the team on the Studio target (currently empty,
      ad-hoc signed), get a **Developer ID Application** certificate, archive, `notarytool submit`,
      `stapler staple`, then attach the DMG to the GitHub release

**A new release:**
- [ ] Move CHANGELOG `[Unreleased]` under the new version. That's 425 commits since v1.2.1: the Explorer edition,
      nested-config fixes, backups moved out of the project folder, analyzer rules labeled honestly.
- [ ] Tag it and publish a GitHub release with notes and the binary attached

**README:**
- [ ] Replace the "vibe-coding" WARNING with an honest line, e.g. "Built with heavy AI assistance and covered by
      1,400+ tests."
- [ ] Fix the clone URL (`github.com/yourusername/...` → `github.com/Joseph-Cursio/SwiftLintRuleStudio`)
- [ ] Fix "Project Structure": it lists a `Core/` folder that no longer exists
- [ ] Add 2–3 screenshots (reuse the App Store ones)
- [ ] Explain the two editions: Studio (direct download, uses your `swiftlint` CLI, measures every rule) and Explorer
      (App Store, sandboxed, built-in SwiftLint, no install needed). Add the App Store link once it's live.
- [ ] Update "Latest release", "What's New" and "Requirements". Explorer needs no SwiftLint install.

**Fresh-clone build check** (an outside user hit "LintStudioUI missing" in April):
- [ ] In a new folder: `git clone https://github.com/Joseph-Cursio/SwiftLintRuleStudio.git`, then
      `xcodebuild -scheme SwiftLintRuleStudio -configuration Release build`. Do it without your DerivedData or local
      package overrides, or better, on another account or Mac.

**Rules:**
- [ ] Reread the Showcase category's About post just before posting, in case its rules changed

### The post

- [ ] **Title:** says what it is, e.g. "SwiftLint Rule Studio: a Mac app for exploring and configuring SwiftLint rules"
- [ ] **First lines:** the Rule Audit hook, which trial-runs every disabled rule and shows what each would find, with a screenshot
- [ ] Say it's a **front end for SwiftLint, not a replacement**, and credit the SwiftLint project
- [ ] Links: download (App Store and/or DMG), source, release notes. Requirement: macOS 14+
- [ ] A short explanation of the two editions
- [ ] AI-assistance disclosure, matching the README line
- [ ] Pricing: "free, always". Mention that a separate paid product, RuleStudio Teams, is planned, so nobody is surprised later
- [ ] End with one concrete question for readers, e.g. "Which SwiftLint config chores would you want a GUI for?"

### Timing and follow-through

- [ ] Post in **January**, after approval, Tuesday to Thursday, US morning. If approval slips past January, wait
      for it rather than posting without a download.
- [ ] Check replies often in the first 48 hours and answer every one
- [ ] Turn bug reports into GitHub issues and link them in your reply
- [ ] Save a later post for a big milestone (e.g. a Studio DMG; RuleStudio Teams, a separate project, can have its own announcement), keeping within the "handful per year"
