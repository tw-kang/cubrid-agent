# Changelog

All notable changes to cubrid-agent are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) (see the
[Version note](#version-note) at the end of this file).

## [Unreleased]

- (minor) **The lint hook checks the half-year and backport path of a TC file git already
  tracks.** For a `cbrd_*.sql` file under `sql/_13_issues/<half-year>/cases/`, these checks now
  skip a file only when `origin/develop` or an `origin/release/*` branch of its clone holds a file
  at the same path. Before, they skipped every file git tracks, so a misplaced TC passed once it
  was `git add`ed and written again. Now the placement check fails and the submit gate blocks it.
  A path that only an `origin/release/*` branch holds passes whether git tracks the file or not,
  because release branches hold `sql/_13_issues/` TCs that `origin/develop` does not have. A
  clone without `origin/develop` still skips a file git tracks. A committed file has to be in the
  half-year of the author date of the first commit on its branch that added it, so an edit after
  the half-year turns does not ask to move it. A commit that `origin/develop` or an
  `origin/release/*` branch has is not on its branch. A file not committed yet has to be in the
  current half-year, as before. The half-year message names that half-year, and it now says to fetch `origin`, not only
  `origin develop`, when that TC is merged.

## [1.3.0] - 2026-12-21

- (minor) **The lint hook fails a backport written in the current half-year when
  `origin/develop` holds its TC in another half-year.** A `cbrd_*.sql` file under
  `sql/_13_issues/<half-year>/cases/` that git does not track yet now fails the placement check
  when `origin/develop` of its clone has no file at that path but has a file of the same name in
  another half-year directory of `sql/_13_issues/`. Before, such a file passed in the current
  half-year. In an older half-year such a file failed already, and its message now names the
  `origin/develop` path instead of the current half-year. The submit gate blocks while the check
  fails. The whole file name decides: a new split file such as `cbrd_xxxxx_<keyword>.sql` passes
  when `origin/develop` has no file of that name, and a file of that name outside
  `sql/_13_issues/` does not count. A file git already tracks passes as before.

## [1.2.1] - 2026-12-21

- (patch) **The lint hook accepts a backported Correct Error TC at the path it has on
  `origin/develop`.** The testcase repo's rulebook keeps that path when a TC is backported, so on
  a release branch it can be an older half-year directory than the one you write in. A `.sql`
  file under `sql/_13_issues/` that git does not track yet now passes the half-year check when
  `origin/develop` of its clone holds the same path. A file at a path that `origin/develop` does
  not hold still has to be in the current half-year, and the message for it now adds that a
  backport keeps its `origin/develop` path and to fetch `origin develop` if the develop TC is
  merged.

- (patch) **`scout.sh` names the path a backport keeps.** For a Correct Error issue whose TC is
  already on `origin/develop` of `$TC`, the scout prints that path with "a backport keeps this
  path" under the half-year directory it names for a new case. It reads the local ref, so a clone
  on a release branch gets the line too, and the scout still makes no network call. **After you
  update the plugin, run `/setup-cubrid-agent` again**: the skills call the copy in
  `~/.cubrid-agent/bin/`, and only setup replaces it.

## [1.2.0] - 2026-11-11

- (minor) **`scout.sh` stops when the testcase clone's `origin/develop` lacks the deployed rulebook.**
  The scout now checks that `origin/develop` of `$TC` holds the seven rulebook files of
  `cubrid-testcases` — the root `AGENTS.md`, and `AGENTS.md`, `rules/writing-rules.md` and
  `rules/test-perspectives.md` under both `sql/` and `medium/`. When one is absent, as in a clone
  last fetched before the rulebook was deployed, it prints one line that names the file and
  `git -C <clone> fetch origin`, and exits 1 instead of going on. It reads the local ref, so it
  still makes no network call, and the branch the clone has checked out does not matter. Its
  answer now names `sql/rules/writing-rules.md` "Place and files" as where the TC path comes from.
  **After you update the plugin, run `/setup-cubrid-agent` again**: the skills call the copy in
  `~/.cubrid-agent/bin/`, and only setup replaces it.

- (minor) **`create-sql` and `author-testcase` take the TC rules from the testcase repo's
  rulebook.** Both read its seven files from `origin/develop` of `$TC`, whatever branch the clone
  has checked out, and stop when a read fails; the rules they carried in their own text are gone.
  A TC they write now follows that rulebook: its path comes from `sql/rules/writing-rules.md`
  "Place and files", an error case is checked by its `Error:` code, `--+ server-message` wraps only
  a `DBMS_OUTPUT` check, the plans of a whole file come from an empty `.queryPlan` file,
  `Coverage:` has one line per case, and the commit message starts with `Add sql testcase for`.
  When the scout stops because `origin/develop` lacks the rulebook, the skills tell you to run the
  `git -C "$TC" fetch origin` it prints and do not fetch by themselves. `author-testcase`'s static
  review checks the commit message by `sql/AGENTS.md` "The PR" too. `author-testcase` and
  `debug-check.sh` no longer say that CI runs the release build: CI runs a debug build, and the
  answer is still confirmed on the release build.

- (patch) **The submit gate no longer blocks a TC whose header block runs past 20 lines.** The
  testcase repo's rulebook gives each case its own `Coverage:` line and sets no length for the
  header block, so a TC with many cases has a long one. The lint hook stops recording
  `lint.header_size` and no longer reports "header is N lines (max 20)", and the submit gate no
  longer reads that field. The hook no longer advises on the header block's length either, so it no
  longer tells you to shorten the `Coverage:` list, and `author-testcase` no longer counts a
  header-length miss among the lint violations to clear. A run directory from before this release
  keeps working: a `header_size: false` in its manifest no longer blocks the pull request, and the
  next `.sql` write removes the field.

- (minor) **`review-testcase` judges a PR by the testcase repo's rulebook, read from
  `origin/develop` of the clone, not by the copy in the PR.** The skill now reads the deployed
  rulebook of `cubrid-testcases` with `git -C "$TC" show origin/develop:<path>` and stops when a
  read fails. It never reads the rulebook files in the PR worktree, so a PR that edits a rule
  cannot pass by its own edit. L1 points at `sql/rules/writing-rules.md` "New TC" (and "Changing
  an existing TC" for a changed TC), `sql/rules/test-perspectives.md` "What sql TCs cannot check",
  `sql/AGENTS.md` "The PR", and the `medium/` files for a TC that belongs there, instead of the
  `create-sql` checklist; an expected result at the end of an `evaluate` label after `; result =`
  is no longer a finding. The perspective catalog keeps the review questions that the rulebook
  does not hold, names the rulebook section of each perspective, and leaves the list of L1's
  sections to the skill. Few-shot entries that the rulebook contradicts now point at it: a
  still-open bug follows `sql/rules/writing-rules.md` "Answer files" instead of a kept `-- BUG`
  comment, and an error case is checked by its code, not its message. The review calls `scout.sh`
  first: exit 1 stops it, and it tells you to run the fetch the scout prints; exit 3 lets it go
  on, and only a missing CUBRID build or CTP makes it skip L3.

## [1.1.1] - 2026-11-03

- (patch) **The shipped skills no longer point at decision records that are gone.**
  `setup-cubrid-agent`, `author-testcase` and `gate-resolved` cited `.agents/adr/…` files and ADR
  numbers, `setup.sh` printed one in its output, and the `gate-resolved` evals cited one deleted
  long before. The repository no longer keeps ADRs, so those pointers led nowhere. The rules they
  pointed at are unchanged and still written in each skill.

- (patch) **`review-testcase` now states the real period its review perspectives rest on.**
  `review-perspectives.md` and `few-shot-bank.md` said the 1,358 classified comments, the lens
  distribution and the few-shots came from five years of mining (2021-07 to 2026-07). They
  cover only PRs merged 2023-11-23 to 2026-07-15, because the PR list stopped at its 1,000-PR cap.
  Only the raw comment collection and the top-reviewer list reach back to 2021-08. The few-shot
  bank had also given its size as 44 since it was written; it now says 43. The other
  numbers are unchanged.

## [1.1.0] - 2026-10-12

### Changed

- (minor) **The preparation phase now answers itself in one call.** `author-testcase` and
  `create-sql` open with `~/.cubrid-agent/bin/scout.sh CBRD-XXXXX`, which reports in a single answer
  what used to be eight separate look-ups: which helpers, CTP, build and credentials this machine
  has, which tree the testcase belongs in and which sibling documents that area's conventions,
  whether the corpus already covers the repro (`--grep <pattern>`, because the same repro often sits
  under another name), and how far the run has got. It only reads — no writes, no network — so the
  orchestrator and the author lane can both call it at any point. When something is absent it names
  it, says what its absence costs, and stops, so a missing build or an unauthenticated `gh` shows up
  at the start of a run instead of at Verify or at the pull request.

- (minor) **The `author-testcase` lanes now hand their reports over as files.** Each lane — the
  author, the static review and the answer review — writes its report to
  `~/.cubrid-agent/CBRD-XXXXX/<lane>-<n>.json` and returns only a verdict and one line, and the
  orchestrator passes the next lane that path instead of repeating the report back into the
  conversation. Every round keeps its own file, so a run leaves its review history on disk for a
  human to read. The report is JSON with a fixed shape, so the step that reads it can turn back a
  report that dropped a required field instead of recording nothing and reading as a clean run. The
  orchestrator also no longer watches the filesystem to learn that a lane finished — the lane's
  return is that signal.

- (minor) **The preconditions a run rests on are no longer retyped by hand.** The static review lane
  records each condition that decides whether the run proved anything in its own report, and
  `~/.cubrid-agent/bin/record-preconditions.sh CBRD-XXXXX --from <report>` moves it into the run
  manifest; the answer review closes each one with its evidence through the same call. Neither lane
  can do the other's half — the review that runs before execution cannot mark a condition verified,
  and the one after it cannot introduce a condition nobody raised. A report that dropped the field
  is refused rather than recorded as none, because an omission and "this run needs none" are
  different answers and the second is written as an empty list; so is a report that gives one id to
  two conditions, since the id is what the second review closes against. Whatever is still
  unverified is named on every call and carried into the run report and the pull request body, where
  it says the result is inconclusive.

- (minor) **The TC convention lint now judges the five shapes that break CTP's line splitter**, so a
  testcase that would silently stop running is caught on the `.sql` write instead of by a reviewer
  reading CTP's Java source. The five are a semicolon ending a header line, an odd number of
  apostrophes in an `evaluate` label, a label that does not close with an apostrophe and a semicolon,
  a prepared name never released, and a line-leading `@`, `$` or `--+` that CTP does not recognise as
  a directive. Each says what CTP does with the line and what to write instead. The submit gate now
  blocks on all five, recorded in the run manifest as `lint.header_no_semicolon`,
  `lint.evaluate_quotes`, `lint.evaluate_terminator`, `lint.prepare_released` and `lint.directives`;
  a manifest written before this release keeps passing, because an absent field is read as clean.

### Fixed

- (patch) **A run manifest written after the schema example now gets through Verify.** The example
  that `author-testcase` points at recorded the testcase under `author.sql` and the branch at the top
  level, while the helpers read `author.path` and `author.branch`. A manifest that followed the
  example stopped `verify-run` with "manifest has no .author.path". The examples now use the keys the
  helpers read, and the invariant check fails when a helper reads an `author` key the example lacks.

## [1.0.3] - 2026-08-07

### Fixed

- (patch) **The TC gate reminder now speaks only in a session that did testcase work.** It reads
  state under `~/.cubrid-agent/`, not the working directory, so it used to fire in every project on
  the machine — including repositories that have nothing to do with CUBRID testcases. The two hooks
  that already recognise testcase work — the convention lint on a TC `.sql` write, and the submit
  gate on a TC pull request — now mark the session, and the reminder stays silent in sessions that
  carry no such mark. A run abandoned in an earlier session is no longer raised in an unrelated one;
  the run directory and its branch still hold the work.
- (patch) **A submitted run is recorded as submitted.** `author-testcase` now sets `submitted` in the
  run manifest once the pull request exists. Nothing wrote that field before, so the triage query in
  the setup runbook and the stop reminder both read a finished run as still in flight.
- (patch) **Stopped the TC gate reminder from firing on a standalone verify run.** A manifest that
  `verify-sql` wrote on its own carries no authoring gate that could ever close, but the Stop hook
  counted it as an unfinished run. It repeated the reminder on every stop for seven days, and named
  the run `?`, so nobody could find which one it meant. The reminder now counts only runs that
  authored something, and it names a run by its directory when the manifest carries no issue key.

## [1.0.0] - 2026-08-06

### Rollout stage

This release is **Stage 2 — team-internal rollout**: teammates install the plugin and invoke the
skills by hand, and every Jira or GitHub write is gated on that human invocation. Unattended
operation — triggers, cron, pod execution — is not in this release. What the stages are, which one
comes next, and the history of getting here live in CUBRIDQA-1425; this file records only where the
released version stands.

### Changed

- **Repackaged as a Claude Code plugin (dual channel).** The repository root is
  now a plugin (`.claude-plugin/plugin.json`) and a self-referencing marketplace
  (`.claude-plugin/marketplace.json`, `source: "./"`). Claude Code installs it as
  a plugin; other agent CLIs install individual skills with `npx skills add`.
- **Absorbed the component skills.** The 18 CUBRID component testcase skills
  (previously the external `tw-kang/skills` repo, wired in by clone + symlink)
  now live under `skills/qa/`, imported with full git history.
- **Renamed skills to an action-oriented convention.** `cubrid-<cat>-tc-create` /
  `cubrid-<cat>-tc-verify` became `create-<cat>` / `verify-<cat>` (underscores
  corrected: `cdc_repl` → `cdc-repl`, `ha_repl` → `ha-repl`, `ha_shell` →
  `ha-shell`). The three orchestrators were renamed `resolve-gate` →
  `gate-resolved`, `tc-author` → `author-testcase`, `tc-reviewer` →
  `review-testcase`.
- **Declared six skills in the plugin.** `plugin.json` `skills[]` registers the
  pipeline five — `gate-resolved`, `author-testcase`, `review-testcase`,
  `create-sql`, `verify-sql` — plus the `setup-cubrid-agent` entrypoint. The other
  16 stay on disk under `skills/qa/` but the plugin does not load them: the default
  `skills/` scan does not recurse into `skills/qa/`, so only declared paths load.
  Reach those 16 through the `skills` CLI channel.
- **Ported the hook gates to plugin form.** The three quality-gate hooks
  moved from `.claude/settings.json` + `.claude/hooks/` to `hooks/hooks.json` +
  `scripts/`, addressed with `${CLAUDE_PLUGIN_ROOT}`.

### Added

- At least three skill-creator evals for each promoted skill.
- **A measured account of how an update arrives, in README and `docs/setup.md`.**
  Four timed deliveries landed between twenty-four seconds and nine minutes into a
  session, with no manual command. The same note states the two limits that follow
  from it. The check runs once per session, and it is rate-limited between sessions,
  so a session opened soon after your last update delivers nothing however long you
  keep it open. Both files put the two commands that pull immediately next to the note.

## Version note

Claude Code compares the `version` that `plugin.json` declares. A change therefore
reaches installed copies through a **bump**, not through a commit — push without a bump
and every installed copy stays on what it already has.

Each bump adds one dated section above, in the `## [x.y.z] - YYYY-MM-DD` form this file
already uses. That section is also the release notes of the matching GitHub Release,
word for word. Read it there before you install, or read it here after.

Which digit moves tells you what the release asks of you:

- **major** — you have to change something to keep using the plugin. The entry says what.
- **minor** — a new capability. What you already use keeps working.
- **patch** — the same thing, done more correctly.

Entries under `[Unreleased]` are tagged with the digit they claim — `- (minor) …` — so
the number of the next release is already decided when it is cut.
