# Architecture

`unfplap` is one entry, one per-act node, one roster, a Core layer and a Feature layer.

## Roots

`main.gd` is the only composition root. It constructs the Core and Feature services in one ordered
list, wires them, binds the act factory to `act_lock`, creates the player nodes, and runs the
lifecycle broadcasts. It owns no offer, act or presentation rule.

`act_lock` is a plain owned object, not a Node. `act/node.gd` is constructed by its factory and
parented to the entry; the roster parents the per-mare nodes to the mare bodies.

## Layers

- **Core** is the mod’s standing boundary to the base game and other mods. Only Core reads
  base-game scripts and names base-game autoloads. Core may read other Core facades, node contracts
  and Shared; it never reads Feature internals.
- **Feature** is the mod’s own rules, content and presentation. It reads the base game only through
  Core facades and node/act contracts; it reads Shared and public Feature contracts.
- **Shared** is `shared/` only: game-free and service-free.

A layer is not a lifetime. Every service is one instance constructed by the entry; Lifetime says
what its standing data is bound to, not when the instance is created. A process-lifetime service is
not reset on world close and may still release world-bound references; a world-lifetime service’s
standing data is cleared or rebuilt on close.

Base-game **assets** are free to every layer; the Core-only rule covers base-game scripts and
autoloads. The mod’s `assets/` and `shaders/` are free resource trees, not modules.

## Modules

A **module** is a collection of code at the top level: one directory or one file below the mod root.
A **sub-module** is a collection at any deeper level: `act/body/` is a sub-module of `act`.

**Kind** is the structural shape of a module:

- `service`: a top-level module with `api.gd` and no `node.gd`.
- `component`: a top-level module whose public surface is the reviewed file list on its
  `architecture/modules.json` row; no `api.gd` and no `node.gd`.
- `node`: a module with `node.gd` and no `api.gd`. `node.gd` serves the function of `api.gd` for the
  node; its contract is defined only in that file.
- The anatomy module is the one locator exception: `anatomy/api.gd` is the module’s public entry,
  not a service facade, and its per-body contracts are `node.gd`.
- `shared`: the `shared/` module.
- `entry`: the mod entry point, `main.gd`.
- `contract`: the root `api.gd`, the frozen cross-mod API. It is not a service.

A **facade** is a file role, not a Kind: a module’s boundary file, `api.gd` for a service or
`node.gd` for a node. Only communication between top-level modules must use it. Sub-modules inside
one top-level module may talk freely, respecting public/private class members. A service facade may
be a Node instance; the module is still a service because Kind is the module shape, not the base
class.

Every module row declares **`public`**: the files other owners may preload. A service’s list has
exactly one `api.gd`, plus a documented extension point where one exists; a component’s list is its
reviewed file list; a node’s list is its `node.gd` contract or contracts, and anatomy also lists its
`api.gd` locator; the contract row lists `api.gd`; the entry row is empty; the shared row is empty
because the shared kind is fully open.

The classification is one table. A service carries no per-facade classification header;
`architecture/modules.json` is the single module table the gate reads, and the table below is its
human view.

## Classification

| Module | Kind | Layer | Lifetime |
|---|---|---|---|
| `main.gd` | entry | Core | process |
| `api.gd` | contract (cross-mod) | Core | process |
| `config` | service | Core | process |
| `extensions` | service | Core | process |
| `world` | service | Core | world |
| `body` | component | Core | body |
| `debug` | service | Core | process |
| `hud` | service | Core | process |
| `integrations` | service | Core | world |
| `audio` | service | Feature | process |
| `dialogue` | service | Feature | process |
| `history` | service | Feature | world |
| `mares` | service | Feature | world |
| `tails` | service | Feature | world |
| `body_change` | service | Feature | world |
| `stool` | service | Feature | world |
| `act_lock` | service | Feature | world |
| `act` | node | Feature | act |
| `poses` | service | Feature | process |
| `player_initiator` | node | Feature | body |
| `anatomy` | node | Feature | body |
| `heat` | node | Feature | body |
| `shared/` | shared | Shared | process |

Lifetime values are `process` (the service or shared module is not reset on world close), `world`
(its standing data is cleared or rebuilt on close), `act` (one live act) and `body` (one presented
body). `body` is a Core component; its handles are world-bound and have body lifetime. The table
has four axes. `config`, `extensions`, `debug`, `hud`, `audio` and `dialogue` are process-lifetime;
`world`, `integrations`, `history`, `mares`, `tails`, `body_change`, `stool` and `act_lock` are
world-lifetime.

## Services

**Core**

- `config` is the settings authority and the two player files.
- `extensions` is the cross-mod extension registry: owner-scoped member and anatomy layers and
  the act's external control claims, read by the systems that consume them.
- `world` owns the bound world and player, the shared scene rules and the typed views around them. It
  never answers whether.
- `hud` is the one screen surface.
- `debug` is the process debug surface; one action per file, and a module’s debug-only primitive
  carries the `debug_*` name.
- `integrations` is the optional bridge to other installed mods.

**Feature**

- `poses` owns the pose definitions, authored documents, transition definitions and the per-act
  pose runtime. It is the one pose boundary for the Act and the offer paths.
- `audio` holds the cue pool and the outside-act smack.
- `dialogue` holds the conversation bridge and the model transport.
- `mares` is the live rosters, act readiness, the durable identity gate and the proactive initiative;
  it creates the per-mare Heat and Anatomy nodes.
- `history` is the lasting record and the memory.
- `tails` owns tail seating, dock rebuild and dock visibility, independent of the anatomy.
- `body_change` and `stool` are the feature services.
- `act_lock` is the one live act: ownership, serial and lifetime.

Each service facade is `api.gd`. A node has `node.gd` and no facade. A component has neither: its
public surface is the reviewed file list on its `architecture/modules.json` row, and the rest of
its directory is private. The Act and its parts live under `act/`; the pose service and its definitions live under `poses/`;
the per-body nodes are
`player_initiator/`, `anatomy/mare/`, `anatomy/anon/` and `heat/`. The mares service's initiative
lives under `mares/initiative/`. The act’s anatomy adapter lives in `act/anatomy_stage.gd`.

## Components

A component is a collection of classes for one concept. It is not a service and it is not a node: no
facade and no scene contract. Its shape inside the directory is free. The module row names its public files; only those files may be preloaded from outside, and every
other file is private. The module
table owns its kind, layer and lifetime.

`body/` is the registered component: the stable mare and player body handles, the form record they
carry, the presented-body game reads they answer directly and the passive physical, coat, tail, wing
and face views. One handle per presented entity is shared by everyone that holds a body:
`Body.for_id` creates it bound on the first ask, rebinds it in place when the body leaves, and
`Body.of` is the reader’s fallback when only a node is at hand and it never retargets the handle; the
component alone retargets it. The Act asks for the mare’s handle; the body session and the
presentation modules remain act parts under `act/body/`, and they read it without retargeting it. Raw
presented-body reads belong to `body/` alone, so the act’s presentation package sits on the
body-access ledger with every other consumer, and the ledger may only shrink.

The body component is Core. Its presented-body reads go to the base game directly and do not route
through the world facade; the navigator view, the scene rest release, the bound player resolution and
the camera read still use the world service. A base-game or another mod’s resource is preloaded by
its full `res://…` path; a file inside this mod stays relative to the file that names it.

## The act

One Act runs one act: `Start -> Progress (ACTIVE/CLIMAX) -> Afterglow -> Finish(reason)`. Finish is
the one end sequence. `_exit_tree` is the one lock release. The Act holds the mare id and asks the
body component for her shared handle, then re-reads her body through it; a body change rebinds the
body session and its parts without resetting the state.

The Act owns its parts as typed modules: pose, camera, hands, readiness, input, consent, hold,
stool, the held afterglow presentation, aftercare, the shape conversation, integrations and the
optional VR module. The body session is the body seam: the stable handles and the ordered
lifecycle, with face, reactions, kiss, wings and the per-act voice behind one presentation handle.
The summary is a plain grader Finish calls, not a part; the aftercare beat is a short-lived node
that outlives the Act. The Act node runs the fixed step and the render pass. `T.Act` is its own data — the identity, the
clock, the phase words, the step's scene reads and the one verdict — and `T.Parts` is the live
handle record it fills once. The states drive both; a part takes the values it reads as arguments
and returns its own one-shot result, and none declares an engine frame callback.

## Proposals

`PlayerInitiator` owns the player’s target filter, hint and press. The mares service’s initiative
owns one near act-ready mare’s pacing, reasoning, walk and ask; the service walks the roster one
mare per tick and steps the one live route. Both build the same typed start request and call
`act_lock`. There is no offer, initiation, negotiation or venue service.

## Data and gates

Cross-service records live in `shared/types.gd`; the act publishes `shared/act_live.gd`, the one
snapshot the services outside it read. Inside the act, a record shared across subpackages lives in
`act/types.gd`; a subpackage’s own records live in its types module. The config handle and the
per-file log view are the two static imports. The static gate is `scripts/check.sh --static`; its
rules were rewritten with the node/per-act model. The frozen cross-mod API is `api.gd` and
`docs/api.md`.
