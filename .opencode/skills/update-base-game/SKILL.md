---
name: Update base game
description: "Check and update Unfplap against a new Home: Equestria base-game version. Use only when the user invokes /update-base-game."
metadata:
  opencode/autoinvoke: false
---

# Unfplap base-game update

Run from the mod repository root (`mods/unfplap`). The game project around it is a separate
repository: read it, never edit it. This runbook checks the mod against a newer game build; it does
not release the mod and it does not change the mod's version or changelog.

## 0. Preflight

- `git status --short` should be clean or contain only the work this run will touch. Stop and ask
  when unrelated work is present.
- Confirm the game checkout is at the new build and note the mod's recorded target version. The
  source `project.godot` version and the player-facing release are separate facts: a release can be
  a patch on the recorded base. The mod's metadata follows the base the release tooling compares,
  not the release's marketing number.
- The external runtime set must be present (`scripts/fetch_assets.sh` once in a fresh checkout).
- The game project's import cache must match its source. A source boot that fails on missing game
  assets or game tooling is an environment failure, not a mod failure; rebuild the cache once
  before trusting a smoke or lab result. Keep that distinction in every report.

## 1. Establish the delta

- Identify the game build commits that bracket the change: the build the mod records and the new
  checkout. Read the diff between them with generated data, assets and build output filtered out.
- The code delta is the compatibility surface. Search the mod for every direct game reference: a
  base-game preload, the `/root/Settings` and `/root/Mods` autoloads, and the game members read or
  written. Do not work from a maintained checklist: the mod's own references are the current truth.
- The legacy `game.gd` accessors are frozen; a renamed, removed or re-signed member is fixed
  where the mod reads it, not in a boundary layer. A change in an accessor is a drain candidate,
  not a new home for the read.
- Classify every finding:
  - **Breaking** — a member, signature, preload path, page internal or loader contract the mod
    depends on changed or vanished.
  - **Behaviorally compatible** — the mod still runs, but a game rule, pace, default or
    presentation changed. Decide whether the mod's docs or defaults must follow; a player-facing
    change needs the user's approval.
  - **Environment** — missing source data, a stale import cache, an editor dialog or a game tool
    failure. Not a mod defect; report it as a setup step.

## 2. Let the gates find the rest

- Run the parse/static gate and the full suite early. The parse gate catches preloads and typing;
  the suite catches behavior the fakes model. Run lint after edits.
- A passing suite is not a runtime check. Boot the game from source with the mod and read the mod's
  own load and entry lines. The entry can load while the world stops on a game-side asset or tool
  failure; do not report that as a mod failure.
- Record the exact commands and their status lines in the final report.

## 3. Source-run mod set

A source run reads only `user://mods`; the installed game's bundled mods are not on that path. When
the installed game has just updated, sync its bundled set into the source-run folder before a source
boot:

- Run `sync_bundled_mods.py --dry-run` in this skill directory first. It reads the install's
  `mods/bundled/bundled_mods.json`, compares the player packs by id and version, and prints the
  moves and copies.
- Apply it with `--install PATH --user-mods PATH` when the defaults do not match the machine. It
  backs up the duplicate player packs beside the mods folder, copies the bundled `.pck` files and
  preserves the player's file-name switches in `mods.cfg`; the bundled `default_on: false` and
  `debug_only` files are disabled unless the player already chose otherwise.
- Keep the player's own mods; a bundled mod the player switched off stays off. A pack that replaces
  game files and was made for an older game version is held; switch it on in Settings > Mods only
  when the user wants it.
- Verify with a source boot and the installed game's Settings > Mods.

## 4. Fix in the smallest unit

- Fix a direct game integration where it lives, with the smallest change that preserves its
  contract. A legacy accessor member touched by the change is a drain candidate, not a new home.
- Add or retarget the suite with the fix; never leave a suite reading an old private path.
- Update a doc only for a claim the change makes false. A claim that is still true is never
  reworded.
- Player-facing settings need the user's approval before implementation; debug details are the
  agent's call.
- No game-repo edits and no JSON merges into game data.

## 5. Metadata and ownership

- `mod.json.game_version` follows the game's base version and the release tooling's equality rule.
  A patch release may not move it; a compatibility bump is a separate commit from release metadata.
- `mod.json.version` and `changelog.txt` change only through the release skill.
- `README.md` is human-owned: report the exact replacement text instead of editing it.
- The cross-mod API and the frozen shared modules keep their approval rules; a base-game update
  never authorizes a surface change.

## 6. Verify and report

- Before the commit: the touched suites, the quick parse gate and lint.
- Once at the end of the code phase: the full check and the full suite.
- Run the manual lab or smoke only when the game cache is healthy. Record what ran and what could
  not; never claim a runtime check that did not happen.
- Report:
  - the game delta and the commits that bracket it;
  - what changed in the mod and why;
  - what was checked and deliberately left alone;
  - every environment failure and the setup step that clears it.

## 7. Commit

- One scoped, imperative subject line, no body, no push.
- The code, its tests and the doc sentences the change makes false are one commit.
- A standalone `docs:` commit is only for docs no code change touched.
- Stage explicitly; never mix unrelated work.

## Stop and ask

Stop before writing when the delta needs:

- a player-facing setting, default or wording change;
- a public surface, cross-mod API or frozen-module change;
- an edit to the game repository;
- a runtime check that the environment cannot support.

Report the finding and the proposed change; do not work around a missing approval.
