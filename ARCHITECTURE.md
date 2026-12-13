# Architecture

`unfplap` is one entry, one per-act node, one roster and a set of process and world services.

## Roots

`main.gd` is the only composition root. It constructs the process and world services in one ordered
list, wires them, binds the act factory to `act_lock` and the initiator factory to `mares`, creates
the player nodes, and runs the lifecycle broadcasts. It owns no offer, act or presentation rule.

`act_lock` is a plain owned object, not a service. `act/node.gd` is constructed by its factory and
parented to the entry; the roster parents the per-mare nodes to the mare bodies.

## Services

- `config`, `world` — process statics. `world` owns the bound world and player and the shared scene
  rules; it never answers whether.
- `hud`, `dialogue`, `audio` — process services. `dialogue` holds the conversation bridge and the
  model transport; `audio` holds the cue pool and the outside-act smack.
- `mares` — the live rosters, act readiness and the durable identity gate; it creates the
  per-mare nodes.
- `history` — the lasting record and the memory.
- `tails` — the world service for tail seating, dock rebuild and dock visibility, independent of
  the anatomy.
- `anatomy` — a small locator (`api.gd`) plus two node contracts, `anatomy/mare/node.gd` and
  `anatomy/anon/node.gd`; the mare node owns its controller and the Surface handle the clothing
  reads, and the purpose-neutral thrust/wink verbs. Its coat line frames are published as a
  `shared/` frame table the clothing adapters read.
- `body_change`, `integrations`, `stool` — the feature services.
- `debug` — the process debug surface; one action per file, and a module's debug-only primitive
  carries the `debug_*` name.

Each service facade is `api.gd` with one `## Scope:` field. A node has `node.gd` and no facade. A
component has neither: its public surface is the reviewed file list in
`architecture/components.json`, and the rest of its directory is private. The Act and its parts
live under `act/`; the per-body nodes are `player_initiator/`, `mare_initiator/`, `anatomy/mare/`,
`anatomy/anon/` and `heat/`. The act's anatomy adapter lives in `act/anatomy_stage.gd`.

## Components

A component is a top-level directory that owns one concept. It is not a service and it is not a
node tree: no facade and no scene contract. Its shape inside the directory is free.

The registry names the component's scope and its public files. Only those files may be preloaded
from outside; every other file is private. A component reads service facades, public node
contracts, shared data, other components' public files and the base game, and never a private file
of another owner. A shared module reads shared data and a component's public files, and no service
facade, node tree or base-game script. A component ships `docs/<id>.md`.

`body/` is the first component: the stable mare and player body handles, the form record they carry,
the presented-body game reads they answer directly and the passive physical, coat, tail, wing and
face views. One handle per presented entity is shared by everyone that holds a
body: `Body.for_id` creates it bound on the first ask, rebinds it in place when the body leaves, and
`Body.of` is the reader's fallback when only a node is at hand and it never retargets the handle; the
component alone retargets it. The Act asks for the mare's handle; the body session and the
presentation modules remain act parts under `act/body/`, and they read it without retargeting it. Raw
presented-body reads belong to `body/` alone, so the act's presentation package sits on the
body-access ledger with every other consumer, and the ledger may only shrink.

A service or component reads the base game directly where it uses it. `body/`'s presented-body
reads do not route through the world facade. The navigator view, the scene rest release, the bound
player resolution and the camera read still use the world service. A base-game resource is preloaded
by its full `res://world/…` or `res://player/…` path; a mod-to-mod preload stays relative to the
file that names it.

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
that outlives the Act. The Act node runs the fixed step and the render pass and hands one reused
`T.Tick` down to the state and its parts; a part writes only its own group and exposes the tick and
present entry points it needs, and none declares an engine frame callback.

## Proposals

`PlayerInitiator` owns the player's target filter, hint and press. `MareInitiator` owns one mare's
pacing, reasoning, walk and ask. Both build the same typed start request and call `act_lock`. There
is no offer, initiation, negotiation or venue service.

## Data and gates

Cross-service records live in `shared/types.gd`; the act publishes `shared/act_live.gd`, the one
snapshot the services outside it read. Inside the act, a record shared across subpackages lives in
`act/types.gd`; a subpackage's own records live in its types module. The config handle and the
per-file log view are the two static imports. The static gate is `scripts/check.sh --static`; its
rules were rewritten with the node/per-act model. The frozen cross-mod API is `api.gd` and
`docs/api.md`.
