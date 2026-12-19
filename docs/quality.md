# Static gates and tooling

The gates that need no running game. The behavioural suites are `docs/tests.md`; the commands are
`WORKFLOW.md`.

## Parse check

The parse gate (`scripts/check.sh`) loads every `.gd` file — tests and tools included — in one
headless engine boot and reports the files that do not load. A run without the tool's parsed line
is a failure. The default run also runs the static gate; `--parse` loads only the changed and
untracked scripts, and `--static` runs the gate without Godot or the fetched assets. The cost is
that boot plus each script's preload closure once, so it must never return to one boot per file.

The parse needs the full game project beside the mod, because preloads resolve against its paths. CI
has no game checkout, so the build job gates on the static gate and the lint. The boot is isolated
like a suite's: an empty bundled-mod directory and a throwaway data home keep the game's built-in
and installed mods out, so the parse measures the mod's own scripts.

## Formatting

No formatter runs. gdformat is deliberately not adopted: it is configurable only by line length
and indentation and conflicts with the repo's style — two blank lines around every function,
trailing commas, parenthesized method chains. It would standardize the layout without improving
readability, sometimes worsen it, and it is pure Python and slow. Keep the layout by review.

## Linting

gdlint lints the shipped scripts and the test suites through a root configuration and a test one,
the latter adding the test-syntax disables; tools stay excluded. The structural rules are disabled
because they conflict with the service layout: public and private state are interleaved by
subsystem, a correct boundary beats a line count, the facades expose many methods and the act code
uses guard clauses. The remaining rules catch naming drift, unused arguments, duplicate loads,
self-comparisons, unassigned expressions and whitespace.

Install the pinned toolchain and run `scripts/lint.sh`; the source-checks CI job runs the same
command and blocks the build on a finding. Pin the toolkit and bump it with a Godot upgrade.

## Comments

Comments carry what the code cannot: rationale, traps, ordering constraints and game quirks, with no
size cap. The comment checker runs inside the lint gate and in the source-checks CI job. Its rules:

- **R4, private names.** No backticked private member, Godot engine virtuals excepted.
- **R5, doc pointers.** Every backticked doc pointer names a doc that exists; heading anchors are
  not resolved, so a heading rename never edits a comment.

`--audit` prints the findings as JSON and `--self-test` runs the fixtures. The gate checks
rename-safety only; whether a comment earns its place is review.

## Complexity

gdradon is not used: it converts GDScript to Python and cannot parse some valid GDScript, discards
every expression so boolean operators are never counted, has no threshold or JSON output and exits
zero on failure. Use a parser-based ratchet if complexity gating is wanted.

## Architecture gate

The static gate scans the preload graph and enforces the ownership model: every shipped path has an
owner, the entry is the one composition root for the process and world lifetimes, every module has
one row in `architecture/modules.json`, game access is direct in the Core layer by the documented
rule (the gate still permits any service or component until the migration tightens it), while the
act and the nodes keep their contracts and `shared/` stays game-free, no `game.gd` accessor exists,
the top preload block is the dependency manifest, every shipped process callback opens one profiler
chunk, a service owns its state behind one typed facade and no file reaches through it, a per-body
node is a `node.gd` contract plus private modules, a pure table two systems share lives in
`shared/`, and the act keeps its one state, its one transition per physics step, its finish order
and its one lock release. File size is reported as a smell, never as a cap.

The checker owns the rule roster: read it before changing the tree it guards. Every rule with a
fixture has both directions in its self-test; the live-tree rules are checked against the current
source, and the ledgers may only shrink. Its maintenance modes — one rule group, the graph, the
surface audit and the ledger writers — run on the checker itself.

## Body access gate

The body-access gate scans the whole mod outside the body component and that component's own tests
for raw presented-body escapes: `Body.node()`, `PlayerBody.rig()`, `PlayerBody.visible_body()`,
`Body.affection()` and `PlayerBody.affection()`. It is advisory while the migration runs: it prints
new and stale rows and the summary, but it does not fail the build.
`architecture/body_access.json` is the baseline, keyed by file and access kind so line moves do not
churn it. The ledger may only shrink. `--audit-body-access` prints every current row;
`--write-body-access` refreshes the baseline.

## Documentation gate

The docs gate checks naming and existence only. A service's doc is `docs/<id>.md`, named after its
directory, non-empty; every `docs/*.md` is a service doc, a component doc named for its directory,
one of the act and node docs (`act`, `anatomy`, `heat`, `player_initiator`) or
one of the project docs (`api`, `component`, `kiss`, `tests`, `quality`, `vr`); every required doc
exists; and no index exists, because the path is the name. A facade's public types carry a `##`
note, and the cross-mod surface's public members carry one too.

The gate never judges a doc's content: what a doc owes its reader, that it does not inventory the
code and that comments do not copy it are contracts in `AGENTS.md` and `ARCHITECTURE.md`.

## Shell scripts

Every bash entry point starts with `set -euo pipefail`; the static gate pins that prelude for every
root and shell script. Rely on the options instead of probing dependencies: `set -e` stops at the
failing command and the shell or tool prints the reason. A presence guard is only for a failure that
would otherwise continue unsafely, which is why the parse gate keeps its Godot probe.

A script that must observe a failure captures the status at that call and keeps `-e`. A script
longer than a couple dozen non-empty, non-comment lines is a smell to extract or move — a review
prompt, not a gate.

## Pack report

The pack report says what ships and how big it is. Its strict mode is what turns a pack diff into a
failure, and the release check and the CI build both run that mode before a pack can ship; the
default report stays advisory. A tree report counts source bytes, a pack report counts packed bytes,
where imported textures and audio appear as their imported artifacts.

Code lines still carry code after a comment is removed, so blank lines and comment blocks do not
count, and the stripping is string-aware. Sizes are printed per language family, with a binary and
sidecar split, and no other section repeats a size.

The report's own self-test runs in the source-checks CI job. The build job requires a clean strict
diff and appends the report to the run's summary, so every run shows the composition of the pack it
produced and a pack that drifts from the tree fails before release.

## Perf report

The perf report turns one lab run into a page and a Markdown summary. It is built on demand: no
source check, test runner or CI job produces it, and it is not a gate: no threshold turns a
regression into a failure, and the raw run stays the evidence. It keeps the profiler's
window rows as the callback-root table and the per-frame chunk series as the stacked timeline, so
an average, a spike and the part that owns it are read together. The engine's frame-time distribution and the
game's cost sit beside the mod's own cost, never as a share of a claimed capped rate.

The report compares with an earlier run by scenario and by chunk, not across them: a start, an
active pass and a finish have different frame counts. It also lists every profiler key the shipped
scripts can emit and which of them the run actually saw, so an unexercised aspect is named instead
of silently missing. The lab's own overhead — the profiler's panel and its window boundary — is part
of the measurement and is called out; the run's world setup and settings travel with the data so a
comparison is only made between like runs.

The mod's mean per-frame target is a soft marker, one millisecond by default: a scenario over it is
coloured and named, and the run still exits zero. The page draws the target across the frame stack,
the scenario table carries a within/over cell, and the tool's option moves the target without
changing the data or turning the report into a gate.
