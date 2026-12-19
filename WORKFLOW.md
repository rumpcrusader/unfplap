# Git workflow

The mod is its own repository at `mods/unfplap`. Run git from there. The game project around it
is a separate repository; never commit game-source changes from the mod repo.

## Every task

1. A fresh checkout needs the external runtime assets once:

   ```bash
   scripts/fetch_assets.sh
   ```

   The audio and anatomy files are not tracked. Do this before `--mod-src`, tests, smoke, a lab or
   a build. `scripts/fetch_assets.sh --sources` also restores the V2 Blender file.

2. Inspect state before editing:

   ```bash
   git status
   git log --oneline -12
   ```

3. Decide the commit-sized units before writing code. A commit is one behavior, setting, refactor or
   test change that fits in one sentence, with the doc sentences it makes false. A standalone
   `docs:` commit is only for docs no code change touched.
4. Keep `master` buildable at every commit. No WIP, no failing tests, no TODO-only commits. If a
   task needs intermediate states, use a short-lived local branch and merge it back only when
   every commit passes.
5. Never mix unrelated work. Stage explicitly (`git add <path>` or `git add -p`), never
   `git add -A` or `git commit -a` while another task has edits.
6. Check before each commit:
   - `scripts/test.sh <suite>...` for the suites that cover it; run it with no argument when it
     crosses several services;
   - `scripts/check.sh --parse` for a quick parse check of the changed scripts;
   - `scripts/lint.sh` for the shipped GDScript;
   - `scripts/test.sh --smoke` for entry/runtime changes;
   - `./lab.sh` for camera/pose changes; the session is in `last-run.log`, and say it was manual.
7. Run the full gate once per task, when the code change is complete:

   ```bash
   scripts/lint.sh
   scripts/test.sh
   ```

   The test runner runs every suite and ends in `TEST_ALL_PASS`; the lint gate checks the shipped
   GDScript. Do not re-run either after every commit or every file.
8. Commit with one scoped, imperative subject line and no body. Include the `.md` sentences the
   change makes false; do not mix an unrelated doc edit into the same commit.
9. A standalone `docs:` commit carries docs no code commit touched: a new contract or a sweep. Run `scripts/check.sh`, `scripts/lint.sh` and the suites that read the edited docs,
   then commit as `docs: <summary>`. See "Documentation commits" below.
10. Commit locally only. Do not push, fetch, pull or force-push. The maintainer may push and tag;
    CI builds and releases from the remote, but the agent never pushes.

## Build

Build only when the user asks:

```bash
./build.sh [--out <file.pck>]
```

Success prints `PACK_VERIFY`, `PCK_SHA256` and `MOD_BUILT <path>`. `build.sh` verifies the fetched
runtime set with `scripts/asset_pack.py`, generates the required runtime list with
`scripts/build_manifest.py`, and `pack.gd` requires the packed files to match it. Build from the git
checkout with the fetched assets; a failed check removes the pack. The mod has no script extension.

An asset edit that is not uploaded yet uses a local contract instead of the release one:

```bash
scripts/pack_assets.sh --local
UNFPLAP_ASSET_CONTRACT=dist/asset_pack.local.json ./build.sh
```

The same variable prefixes `scripts/test.sh` and `scripts/check.sh`. The
manual labs use the local contract automatically when `dist/asset_pack.local.json` exists.
`fetch_assets.sh` and `--upload` always use `scripts/asset_pack.json`, and
`scripts/check_release.sh` clears the variable. See `assets/README.md`.

To preview what a pack contains, in packed bytes, and whether it matches the manifest:

```bash
scripts/pack_report.py --pck dist/unfplap-<version>.pck
```

With no argument the same tool reports the source tree, `--scope` picks `shipped`, `non-shipped` or
`total`, and `--format markdown` is for a job summary. `--strict` turns the diff into a failure; the
release check and the CI build both run it, and `docs/quality.md` has the rule.

- `res://tools/modding/build_mod.gd` is not a release path: it ignores `.pckignore` and recurses
  the whole mod folder. Use `build.sh` for anything you ship.
- Do not leave a `.pck` in the source project's live mods folder while testing `--mod-src`; it
  shadows source edits.
- New `.gd` files must be tracked before a build; the pack manifest reads `git ls-files`.

## Perf lab

The perf lab profiles the settled world and both offerable poses, one frame at a time:

```bash
./lab-perf.sh                 # compare with the newest earlier run
./lab-perf.sh --baseline FILE # compare with a named run
```

Run it on demand only. It is not part of the per-task gate, `scripts/test.sh` or CI: it needs the
live display and the fetched assets, takes several minutes, and its numbers depend on the machine,
the world state and the installed mods. Run it when a performance question needs evidence, not after
every change.

It needs the live display, the game window focused, the test world and the fetched assets. The run
reuses the test world's context but not its autosave, so an interrupted run cannot hand the player a
lying pose. An unfocused window aborts every act at `POSING_IN`, so the lab waits for focus and
fails before the acts. The run is unattended: it starts and ends each act itself, samples the
profiler's window rows and per-frame chunk totals, and writes its raw JSON under
`user://unfplap-perf/`. The five non-act test mares wear panties for the world rows so the hosiery
path is measured every run. The wrapper builds the report in `dist/perf/`:
`index.html` is the readable page and `summary.md` the same data as text; earlier runs are kept under
`dist/perf/runs/` for the baseline. `scripts/perf_report.py` is the reading half and accepts any run
file directly, and the report server below browses the same runs at `/perf`. The report is
evidence, not a gate; `PERF_TIMEOUT` caps the run, `PERF_TARGET_MOD_MS` moves the soft target from
its 1 ms/frame default, and `PERF_OTHER_SHARE` sets the share of the root stack folded into
`other`.

## Report

The three development views — repo growth, the perf lab's runs and the class map — are one local
server:

```bash
scripts/report.sh                    # http://0.0.0.0:8000/
scripts/report.sh --port 9000 --no-open
scripts/report.sh --dump dist/report-site
scripts/report.sh --self-test
```

`/map` is the interactive class map: it rescans the working tree on start and reads imports
through the architecture gate's resolver. `/perf` lists `dist/perf/runs/` and renders a run
without running the lab. `/growth` recomputes the git history incrementally, keeping its rows and
blob measurements in `dist/report/history.json`, so a restart only measures the commits that
changed. A chunk and a growth bar link back to the class they measure, and `/` opens the map. The
server binds all interfaces by default and has no authentication; use `--host 127.0.0.1` on a
network you do not trust.

It is development tooling: nothing under `scripts/` ships, and the command is not part of the
per-task gate, `scripts/test.sh` or CI. `--dump DIR` writes a static copy for a build agent; serve
the directory over HTTP because the map loads its graph as JSON. The tool's README is
`scripts/report/README.md`.

## Lint

`scripts/lint.sh` runs gdlint 4.5.0 over the shipped `.gd` files and the test suites. Install the
pinned toolchain once:

```bash
python3 -m pip install -r scripts/requirements-lint.txt
```

The shipped config is the root `.gdlintrc`; `tests/` has its own `tests/.gdlintrc`, which drops
`tests` from the excluded tree and adds four disables for test syntax. `tools/` stays excluded. The
disabled rules and the formatting, linting and complexity policy are in `docs/quality.md`. The
source-checks CI job runs the same command.

## Commit messages

```text
<scope>: <short imperative summary>
```

One line, at most 72 characters, no trailing period. Reverts use
`revert: <scope>: <summary>` without the quoted original subject. Do not add a body: the reason
belongs in the code comment or the contract doc, not in git.

Scopes: `camera`, `missionary`, `standing`, `thrust`, `hips`, `config`, `hud`,
`dialogue`, `initiation`, `memory`, `audio`, `cues`, `docs`, `tests`, `build`, `ci`, `lint`,
`release`, `anatomy`, `vr`, `report`.

Never use `WIP`, `fixes`, `stuff`, `misc` or `cleanup` as the whole message: say what changed.

Examples:

```text
missionary: start the shot at the old max lean point
settings: stop clamping tuning values in the consumers
docs: state the same-commit rule
revert: standing: follow the dock in the offer
```

## Documentation commits

A code commit carries the behavior, its tests and the doc sentences the change makes false.
`scripts/test.sh` runs once when the code phase is done.

A standalone `docs:` commit is only for docs no code commit touched: a new contract or a sweep. Before it, run `scripts/check.sh`, `scripts/lint.sh` and `scripts/test.sh test_api`
when `docs/api.md` changed. Subject: `docs: <short imperative summary>`.

## Bisect

Every `master` commit passes. There are no intermediate known-good tags; use a release tag or
an explicit commit hash as the good endpoint.

1. Reproduce with a deterministic command. If no test covers it, write the smallest failing test
   or a temporary standalone check. A new test added at the tip does not exist in older commits,
   so bisect with a temporary copy of that test or a check that works at every commit.
2. Start:

   ```bash
   git bisect start
   git bisect bad
   git bisect good <release-tag-or-commit>
   ```

3. Run the predicate:

   ```bash
   git bisect run scripts/test.sh
   ```

   or a targeted suite for speed.
4. Fix, commit the fix with the regression test, then `git bisect reset`.
5. Keep the regression test as the permanent guard.

Docs-only commits do not need bisecting; use `git bisect skip` if one is picked.

## Releases

Use `/release`. The runbook is `.opencode/skills/release/SKILL.md`. The agent prepares and
validates locally; the maintainer reviews the release commit, pushes it and the annotated tag, and
handles CI. A stable `vX.Y.Z` tag also goes to both publish workflows: `publish-store` for the
community store and `publish-index` for the self-hosted mod index. A `vX.Y.Z-rc.N` tag stops at
the GitHub pre-release; the publish scripts refuse it.

## What not to do

- No `git add -A` or `git commit -a` while another task is in the tree.
- No push, fetch, pull, force-push or history rewrite.
- No unrelated doc edit mixed into a behavior commit; no behavior change in a `docs:` commit.
- No generated artifacts or local settings committed.

## Quick regression archaeology

```bash
git log --oneline -20
git log -S "<constant or function>" --oneline
git log -G "<regex>" --oneline -p
git blame <file>
git show <commit>
```

Use commit subjects for intent; code comments state why, not history.
