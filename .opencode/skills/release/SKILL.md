---
name: Release
description: Prepare and validate an Unfplap release. Use only when the user explicitly invokes /release.
metadata:
  opencode/autoinvoke: false
---

# Unfplap release

Run from the mod repository root (`mods/unfplap`). The agent prepares and validates; the user
reviews, pushes the commit and annotated tag, and, for a stable release, handles the store. The
release is done when the tag is pushed. A release candidate (`vX.Y.Z-rc.N`) is a GitHub
pre-release; only the stable `vX.Y.Z` tag goes to the store and index.

## 0. Assets

The act audio and anatomy files are not tracked. They are fetched from one archive on pone.rs and
packed at build time.

- In a fresh checkout, run `scripts/fetch_assets.sh` before anything else.
- If audio or anatomy changed since the committed archive, put the V2 Blender source in
  `sources/anatomy/mare_bits_v2.blend` and run `scripts/pack_assets.sh --upload`. Commit
  `scripts/asset_pack.json` in its own asset commit before the release metadata.
- Do not re-upload an unchanged asset set. The committed URL and hash are reused.
- `scripts/asset_pack.json` is the contract: archive URL, archive SHA-256 and the per-file runtime
  manifest. Never hand-edit it. `scripts/fetch_assets.sh` and `build.sh` both verify it.
- The archive's `sources/` tree is for editing and is never packed. The `runtime/` tree is packed.
- `scripts/check_release.sh` verifies the local runtime set before tests and the build.

## 1. Start

- `git status --short` must be empty.
- Note the current branch; CI requires the tag to be on the repository default branch.
- Read `mod.json` and `project.godot` (`config/version`).
- Run `scripts/prepare_release.sh` with no argument to print the current version, target game,
  last tag and commit count.
- Ask whether this is a release candidate or the stable release, and confirm the target game.
  A candidate is `<next stable>-rc.N` with N starting at 1; the stable release follows the last
  candidate for the same base. A candidate is feature-frozen: fixes and polish only.
- The stable release is a fresh commit even when the code matches the last candidate; it sets
  `mod.json` and the changelog to the stable version.
- If `project.godot` and `mod.json.game_version` differ, stop. Update compatibility in a separate
  commit; do not mix it into the release commit.

## 2. Prepare

Run `scripts/prepare_release.sh <version>`. It updates `mod.json.version`, inserts a changelog
section with `- TODO`, and prints the commits since the previous tag.

Draft the changelog from those commits:

- A candidate section lists only the changes since the previous tag.
- A stable section lists the complete player-facing delta since the last stable release and absorbs
  the candidate sections for the same base: remove their headings and fold their bullets into the
  stable section. Candidate tags keep their own notes.
- Ignore tests, build, docs and internal debug work.
- Group multi-commit feature work into one bullet.
- Do not re-advertise a feature from an earlier release. A major player-visible rework may be one
  `Reworked:` bullet.
- Put fixes and performance work last.
- One line per bullet, no wrapping, no `TODO`.

Show the changelog to the user.

## 3. Commit

Stage only the release metadata:

```bash
git add mod.json changelog.txt
git commit -m "build: release <version>"
```

Do not include unrelated code or docs. If anything else changed, stop and split it into an earlier
commit.

## 4. Validate

Run `scripts/check_release.sh`. It checks the release commit, versions, changelog, target game and
the fetched resource manifest, runs the test suites, and builds a self-verifying preflight pack.
It requires Godot 4.5.2 and moves installed `unfplap*.pck` files to `.pck.bak` before the smoke
test. Before the tag, run `scripts/pack_report.py --pck dist/unfplap-<version>.pck --strict` and show
its report. Show its full review packet; do not summarize away warnings.

Stop. Ask the user to:

- review the release commit and changelog;
- install `dist/unfplap-<version>.pck` and run the relevant lab pass (camera, pose and anatomy
  changes always need this);
- confirm the pack loads in a fresh world and an existing save.

If the user wants changes, amend the local commit and rerun `check_release.sh`. Never amend after
the commit has been pushed.

## 5. Hand off

When the user approves, give the exact push and tag commands from the review packet. Do not run
them. The user pushes the commit to the repository default branch, creates the annotated tag
`v<version>` on the reviewed commit, and pushes the tag.

The release is done when the tag is pushed. CI builds the pack and creates the GitHub release; a
candidate tag is marked as a pre-release. Do not wait for CI, do not poll the store, and do not
create a release state file.

## 6. After the tag

A release candidate stops here. Give this reminder, then stop:

1. Confirm the GitHub pre-release asset and its `.sha256`; install that exact pck once.
2. Tell testers to remove any earlier unfplap pack before installing the candidate.
3. Do not run `publish-store` or `publish-index`; both scripts refuse a candidate tag.
4. Collect fixes for the next candidate.

A stable release continues:

1. Confirm the GitHub release asset and its `.sha256`; install that exact pck once.
2. Run `publish-store` as a dry run, then submit.
3. Approve `mod-store`; the store admin approves the row.
4. Run `publish-index` as a dry run, then submit.
5. Approve `mod-index`; ask the index reviewer to approve the new release revision.

The store dry run previews the pone.rs mirror but does not write the store. The index dry run
reads `scripts/index_listing.json` and the public listing; it does not write either. Set `url` in
`scripts/index_listing.json` once before the first run. The first bootstrap **submit** uses
`dry_run=false` and `create=true`; its output is the listing ID to commit. Later runs leave
`create` off.

## Failure

- Before the tag is pushed: fix, amend the local commit, rerun `check_release.sh`.
- After the tag is pushed: never move or reuse the tag. A candidate becomes `rc.N+1`; a stable
  release becomes a new patch release.
- If `build.sh` reports `ASSETS_MISSING`, `ASSETS_STALE` or `ASSETS_EXTRA`, run
  `scripts/fetch_assets.sh`. If the change is intentional, repack and upload the archive, commit
  `scripts/asset_pack.json`, and rerun the check.
- If `scripts/pack_assets.sh --upload` cannot verify the served archive, stop. Do not hand-write
  the URL or hash into `scripts/asset_pack.json`.
- If `build.sh` fails, fix the pack; do not work around the verifier.
