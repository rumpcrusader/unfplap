# unfplap — mod-specific agent guide

Read `res://mods/AGENTS.md` first and follow its general Home: Equestria mod rules. This file adds
the working knowledge for `unfplap` only. It holds the project rules; the concepts are in
`ARCHITECTURE.md`, the commands in `WORKFLOW.md`, and the service contracts under `docs/`.

## Finding the doc

The directory is the name: a service's directory `<id>/` is its doc `docs/<id>.md`, and its facade
is always `<id>/api.gd`. A component's directory `<id>/` is its doc `docs/<id>.md`, and its public
surface is the `public` list on its row in `architecture/modules.json`. A file under
`act/`, `body/`, `player_initiator/`, `mare_initiator/`, `anatomy/`, `heat/`, `shared/` or
`main.gd` belongs to the system that owns it,
or to its own frozen header. `docs/api.md` is the frozen cross-mod API contract; the project docs
are named after their subject. There is no index, and a new service or component ships
`docs/<id>.md`.

Non-code tasks: a release is `.opencode/skills/release/SKILL.md`; syncing shipped defaults is
`.opencode/skills/sync-settings/SKILL.md`; performance analysis is
`.opencode/skills/perf/SKILL.md`; a boundary or dependency change starts at `ARCHITECTURE.md`.

## Identity and scope

- Mod id `unfplap`; the current version and target game are in `mod.json`. Adult mares only; human
  Anon and AnonPony.
- Character ids are split: the original show ids (`applejack`, `fluttershy`, `rarity`) are the
  mod's **canonical** ids (also called stable ids); the game's reworked spellings are game ids that
  belong only in `shared/pony_id.gd` and at game-facing calls.
- All eligibility, consent and relationship-level gates are in `docs/mares.md`. Two
  **offerable** poses: `missionary` on a bed/couch and `standing` standing; internal poses are not
  offers.
- No pregnancy, conception, content warning, new character or body models. Estrus is an optional
  cycle (`features.estrus_cycle`), on by default and switchable off, that changes timing,
  willingness and dialogue only. The anatomy is an optional, feature-gated addition that never
  replaces a pony's body or rig; its meshes, textures and the act audio come from one external
  resource pack fetched before a build, are not tracked, and the mod does not run without them. The
  act stays off-camera by framing; modelled accessories are allowed.
- Anatomy attaches to every adult identity with `pony_hips`, including mares added by other mods;
  the base-game roster is not an attachment whitelist, and tail seating follows the same rule.
  Acts still need the game's relationship runtime and adult bond.
- Desktop first: VR and seated VR are deferred except the optional standing VR act behind the
  anatomy master.
- The user-facing summary is `README.md`; the per-system contracts are under `docs/`.

## Layers and modules

The module table in `ARCHITECTURE.md` and `architecture/modules.json` classifies each module by
**Module / Kind / Layer / Lifetime**.

- **Core** is the mod’s standing boundary to the base game and other mods: `config`, `world`, `body`,
  `debug`, `integrations`, `entry`, `hud`. Only Core reads base-game scripts and names base-game
  autoloads.
- **Feature** is the mod’s own rules, content and presentation. It reads the base game through Core
  facades and node/act contracts.
- **Shared** is `shared/` only: game-free and service-free.

A module is a collection of code at the top level, a directory or a file. A sub-module is a nested
collection: `act/body/` is a sub-module of `act`. A **service** is a top-level module with `api.gd`;
a **node** is a module with `node.gd`; a service or node module has one boundary file, `api.gd` or
`node.gd`, never both. The anatomy module is the one locator exception: `anatomy/api.gd` is the
module's public entry, not a service facade, and its per-body contracts are `node.gd`. A **component**
is a collection of classes for one concept, with the reviewed public file list in
its `architecture/modules.json` row. A **contract** is the root `api.gd`, the frozen cross-mod API. A
**facade** is a file role, not a Kind: a service’s `api.gd` or a node’s `node.gd`. `assets/` and
`shaders/` are free resource trees, not modules.

Every module row also declares **`public`**: the files other owners may preload. A service’s list has
exactly one `api.gd`, plus a documented extension point where one exists; a component’s list is its
reviewed file list; a node’s list is its `node.gd` contract or contracts, and anatomy also lists its
`api.gd` locator; the contract row lists `api.gd`; the entry row is empty; the shared row is empty
because the shared kind is fully open.

Lifetime is `process`, `world`, `act` or `body`. Every service is constructed once by the entry; a
process-lifetime service is not reset on world close, and a world-lifetime service’s standing data is
cleared or rebuilt on close. The module table records it with the other three axes.

## How to work

Read `WORKFLOW.md` before any task. Commit in small, testable units with a one-line subject and no body; never push.

- **Docs follow the code, same commit.** Land the behavior, its tests and the sentences the change
  makes false in one commit. A standalone `docs:` commit is only for docs no code change touched: a
  new contract or a sweep.
- Settle the design before touching files. Once it is settled, apply every code edit first, then
  check the change. Before each commit run `scripts/test.sh <touched>`, `scripts/check.sh --parse`
  and `scripts/lint.sh`; run `scripts/check.sh` and `scripts/test.sh` once when the code phase is
  done.
- Use one whole-file write for a file that changes heavily, and send independent edits together in
  one turn. A chain of single-line edits costs a round trip each.
- **The shell already runs in the mod directory.** Never prefix a command with `cd`; pass
  `workdir` for the game project root (`../..`) or another checkout.
- Plans live outside the repo. Resolve the path with
  `printf '%s\n' "$HOME/.opencode/plan/$OPENCODE_SESSION_ID.md"` and write there; never create a
  plan file in the repository.
- Start a fresh session once the context has grown past a few hundred thousand tokens; carry a
  short plan forward instead of appending to a long conversation.
- **Player-facing settings need the user's approval.** Agree the setting name, hint wording,
  options and placement (tab, section and order) before implementing one. Debug settings are the
  agent's call: choose those details and report them.

## Definition of done

1. The code, its tests and the doc text the change makes false are one code commit. A standalone
   `docs:` commit is only for docs no code change touched.
2. A new service ships `docs/<id>.md` in the same commit; a new component ships its doc and its
   `architecture/modules.json` row, including its public file list.
3. Suites are added or retargeted; `scripts/test.sh <touched>` passes, `scripts/check.sh` is
   clean and `scripts/lint.sh` is clean before the commit.
4. `scripts/test.sh` passes once, at the end of the code phase.
5. A standalone `docs:` commit passes `scripts/check.sh`, `scripts/lint.sh` and every suite
   that reads an edited doc.
6. New `.gd` files are tracked before a build; the pack manifest reads `git ls-files`.
7. `mod.json.version` and `changelog.txt` change only through the release skill.
8. `README.md` was not edited; a needed change is reported with exact replacement text.

## Service API

Every service facade is `<service>/api.gd`, and every public handle it returns follows these. The
mechanics — facade, typing, state and reach-in rules — are in `ARCHITECTURE.md`
(`## The service contract`).

- **The surface is defined by the consumer, and the service adapts to it.** A member exists only
  because a caller's job needs it and is traceable to that caller; when a consumer needs something,
  the service changes, not the consumer's workaround. *Test: name the caller and the job it is
  trying to do at the business-logic level.*
- **The interface lives at the level of the business need.** A consumer asks for the action, query
  or handle it actually needs; the API never exposes internal steps, state or data structures. It
  need not be a command — a query is right when that is what the consumer really needs.
  *Test: would the consumer otherwise have to reimplement business logic or reach inside?*
- **Internals stay internal.** State, wiring and composition are private; the boundary exposes only
  typed handles that behave like views of the service. No public fields, no reach-ins, no “just this
  once” access; the config service's read-only setting fields are the one exception, and its only
  write is the internal funnel. *Test: can the internal representation change without touching a
  consumer?*
- **The contract is typed.** Every public member carries explicit parameter and return types; the
  compiler and the architecture gate enforce it. Weak types and typing debt are defects, not
  concessions. *Test: would a wrong call fail at parse time rather than at runtime?*
- **Every public surface change needs explicit approval.** Adding, removing, renaming or re-signing
  a public member is proposed with its justification and the list of consumers; an unapproved
  surface change is a defect, however small.

## Component API

A component is a collection of classes for one concept. It has no facade and no node contract, and
it fixes no file name. Its public surface is the reviewed file list on its
`architecture/modules.json` row; every other file in the directory is private. Components are Core.

- **Only the public list is public.** A consumer preloads a public component file, never a private one.
  Adding, removing or renaming a public file is a public-surface change and follows the same
  approval rule as a service member.
- **A component reads outward, not inward.** It may read service facades, public node contracts,
  shared data, other components' public files and base-game scripts. It never reads a
  service-private, node-private or act-private file, and it never reads another owner’s private
  file.

## Non-negotiables

- **Order is load-bearing.** `act/node.gd`'s fixed step (the frame `begin`, the input verbs, the
  state `update` with its parts' ticks and applied hand one-shots, then the anatomy step) and its
  render pass (the snapshot publish, then the state `present` and its render-time pose and camera
  writes), the start ledger, `act/states/finish.gd` and the impact fan-out keep their call order
  until a change deliberately moves one call.
- **One teardown.** `act/states/finish.gd` is the only exit path and its own routes plus the consent stop
  are its only callers; the static gate enforces it. Do not add a second exit
  sequence.
- **A component's public files are only the registry's list.** Internals stay private; no consumer
  preloads a file the registry does not name, and no component reads another owner's private file.
- **Raw body access stays in the body component.** Outside `body/`, code asks the body handle for
  the action or typed view it needs; it does not call `node()`, `rig()`, `visible_body()`,
  `anatomy()` or `affection()`. The body-access gate reports the remaining sites across the mod and
  its ledger may only shrink.
- **No reach-ins, no allocation churn.** A system must not preload `main.gd` or reach into another
  service, and reuses the act's handles and event
  dictionaries instead of allocating per frame. The entry constructs and binds; it never dispatches
  by string or assigns a service's fields. A part owns the values it measures and writes only
  those; another part reads them through the owner's typed reads, and a consumer outside the act
  reads the published `shared/act_live.gd` snapshot.
- **The entry is not a locator.** A Feature service that needs another service preloads its facade;
  a Feature service that needs the bound world or player reads `WORLD`; a Core service owns the
  game handles it binds. Nothing but `main.gd` names `main`
  (the static gate fails on any other shipped file, `tests/` excepted). A new
  long-running service joins the lifecycle with `on_world(host)`, `on_world_closed()`,
  `on_player(body)` and `shutdown()`, and one line in the entry's service list.
- **Base-game access.** Only Core reads base-game scripts and names base-game autoloads; a base-game
  script dependency sits in the Core file’s top preload block. Base-game assets are free to every
  layer. Feature reads the base game through Core facades and node/act contracts; the act and the
  per-body nodes read it through service facades and node contracts; `shared/` stays game-free and
  takes values as arguments. A `game.gd` accessor does not exist: a base-game read lives where it is
  used. Direct access does not bypass a service’s own contract, and no file reaches into another
  service’s internals.
- **No preload re-exports.** A file uses only the preload consts it declares. Reaching another
  module's `const … := preload(...)` fails the gate; enums, nested classes and plain constants stay
  reachable, and `GAME.X` is the one allowed re-export.
- **The top preload block is the dependency manifest.** Every script dependency is a top-level
  `const … := preload(...)` in the contiguous block directly below the doc header, in every `.gd`
  including `tests/` and `tools/`. The two static imports are the config handle,
  `static var C := preload("res://mods/unfplap/config/api.gd").CFG`, and the per-file log view,
  `static var L := preload("<log path>").L("<the file's path below the mod root, without .gd>")`.
  A late or nested preload and a `load()` of a script are gate failures; a runtime asset
  `load(path)` stays allowed. A file inside the mod is named relative to the file that preloads it;
  anything outside the mod — the base game or another mod — is named by its full `res://…` path,
  never by a `..` escape.
- **Config reads.** A service reads its read-only config fields at use, hot or cold. There is no
  bulk act snapshot and no per-act cache: feature flags, presentation values and act values are
  read where they are used. The act's reaction, camera and dialogue configs are built once at
  the act start from the same fields because those services hold state. No default copies, no
  private settings module, no per-service cache; if a hot path regresses, improve the config
  service. One declaration in `config/catalog/`, one shipped value in `config/settings.json`, one
  field read; the framework is `docs/config.md`.
- **No game-file edits and no JSON merges.** Everything lives under `res://mods/unfplap/`.
- **The cross-mod API is frozen.** `api.gd` and `docs/api.md` are edited only with the user's
  explicit approval; that approval starts the task and the edit follows the same-commit rule.
  `tests/test_api.gd` follows the same approval, and is edited only when the plan changes the API
  contract or its fixtures.
- **No global debug hotkeys.** `debug/api.gd` declares none; a debug action is a button in its
  Debug block and the game's dev keys stay the game's.
- **Debug actions live in `debug/`, one file per action.** The executor composes and dispatches;
  another module exposes only the debug-only primitive an action needs, named `debug_*`.
- **A debug-only function is named `debug_*`.** A function outside `debug/` whose reason to exist
  is a debug read, force or render is a debug primitive: name it `debug_*`, keep it beside the state
  it reads, and never call it from a shipped path. A normal action or query the debug tools use — a
  bed, a grant, an eligibility read — keeps its domain name. A debug-only renderer moves under
  `debug/` once it can read a published handle; until then it sits beside its owner, carries the
  prefix on its entry points and allocates nothing while its setting is off.
- **Tests move with the code.** A change is not done while its suite reads the old private path,
  unless it is explicitly retargeted to the facade.
- **A correct boundary beats a line count.** Report `act/node.gd`'s size as information, not a goal.
- **One sink, one profiler.** `shared/log.gd` is the only file that prints, warns, errors or
  builds the mod prefix, and `shared/perf.gd` the only one that reads a clock, an engine
  monitor or the rendering info. Every other script logs through its own `static var L` view and
  calls `PERF`; the view's tag is the file's own path below the mod root without `.gd`, the static
  gate checks that literal, and a second sink or the removed `LOG` handle fails it.
- **Both modules are frozen.** `shared/log.gd` and `shared/perf.gd` are edited only with the
  user's explicit approval; their header is the contract and no `docs/` entry restates it.
- **A timed chunk is one unconditional pair.** `PERF.begin("chunk")` and `PERF.end("chunk")`
  wrap a self-contained block and are never separated by an early `return`: an open frame at
  the frame's end is a bug the profiler reports and drops, not a shape to work around.
- **Performance check.** With **Enable debug** + **Perf output** set to **Log** or **Both**, read
  one `perf` block in an act and one outside it before and after a change that touches the tick, the
  pose, the camera or a service's composition. A chunk that moved into another chunk's row, or a row
  that grew without a matching change, is the signal; record the rows, never a claim.

## Documentation

- The path is the name: a service's directory `<id>/` is its doc `docs/<id>.md`. There is no index
  and no path router; a new service adds its doc, nothing else. `docs/api.md` is the frozen
  cross-mod contract, and the project docs are named after their subject.
- A doc owns its responsibility, its functional meaning (policy, behaviour and outcomes) and a
  high-level map of its internals as roles. It never enumerates what a script, a declaration or a
  file already carries: no file or member inventories, no formulas or step-by-step how, no
  dependency edges, no setting rows, no debug-action rosters, no test lists, no numeric defaults,
  no call counts. Concept names, setting names and control names stay where behaviour needs them.
- A facade's non-underscore members are its surface; `_` marks internals. A `##` note above a
  facade's public type, and above every public member of `api.gd` that is not a preload const,
  states the rule the signature cannot. Public facade functions without a note stay advisory:
  `--audit-surface` prints them, and it is not a gate.
- **Docs follow the code, same commit.** Documentation means both `.md` files and code comments. A
  claim a change makes false is fixed in the commit that makes it false. A standalone `docs:`
  commit is only for docs no code change touched: a new contract or a sweep. Fix only the claims
  that became false; a claim that is still true is never reworded.
- **Comments state what the code cannot.** A comment carries the rationale, trap, ordering
  constraint or game quirk the code cannot, and no size cap applies. Do not restate a doc sentence,
  a member name, a count, an ordinal or a numeric value the code owns; a rename must never force a
  comment edit. The comment gate checks private names and doc pointers, in `scripts/lint.sh`.
- **A description says why, not what.** A file or class description states the reason it exists; it
  never lists its members, restates a function's own comment or repeats the docs. One sentence of
  what a component does is allowed only when the why cannot stand alone. This binds a file when it
  is touched; existing descriptions are not swept.
- A doc names settings and behaviour, not copied numeric defaults; the shipped
  `config/settings.json` is the source for the default and the declaration in
  `config/catalog/` for the bounds.
- `docs/api.md` is the only cross-mod API contract. `README.md` is human-owned: do not edit it;
  report the needed change with exact replacement text.

## Commands

```bash
scripts/test.sh [<suite>...]  # no argument runs every suite; also --list, --smoke (failures only)
scripts/check.sh [--parse]    # no argument parses every script and runs the static gate
scripts/lint.sh               # gdlint over the shipped scripts
./lab.sh                      # manual lab
./lab-perf.sh                 # on demand only; never part of the test gate or CI
scripts/report.sh             # growth, perf and class map on one port; --dump, --self-test
```

Everything else — run from source, the labs, build, bisect and release — is in `WORKFLOW.md`.
