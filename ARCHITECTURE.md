# Architecture

`unfplap` is one entry, one per-act node, one roster and a set of process and world services.

## Roots

`main.gd` is the only composition root. It constructs the process and world services in one ordered
list, wires them, binds the act factory to `act_lock` and the initiator factory to `mares`, creates
the player nodes, and runs the lifecycle broadcasts. It owns no offer, act or presentation rule.

`act_lock` is a plain owned object, not a service. `act/node.gd` is constructed by its factory and
parented to the entry; the roster parents the per-mare nodes to the mare bodies.

## Services

- `config`, `world` — process statics. `world` is the one live-scene read facade and the world gate.
- `hud`, `dialogue`, `audio` — process services. `dialogue` holds the conversation bridge and the
  model transport; `audio` holds the cue pool and the outside-act smack.
- `mares` — the live rosters, act readiness and the durable identity gate; it creates the
  per-mare nodes.
- `history` — the lasting record and the memory.
- `anatomy` internals — two nodes, one shared internal core; no facade service. Its coat line
  frames are published as a `shared/` read model for the garment lift.
- `body_change`, `integrations`, `stool` — the feature services.
- `debug` — the process debug surface.

Each service facade is `api.gd` with one `## Scope:` field. A node has `node.gd` and no facade. The
Act and its parts live under `act/`; the per-body nodes are `player_initiator/`, `mare_initiator/`,
`anatomy/mare/`, `anatomy/anon/` and `heat/`.

## The act

One Act runs one act: `Start -> Progress (ACTIVE/CLIMAX) -> Afterglow -> Finish(reason)`. Finish is
the one end sequence. `_exit_tree` is the one lock release. The Act holds the mare id and a stable
body handle and re-reads her body from `mares` through it; a body change rebinds the body session
and its parts without resetting the state.

The Act owns its parts as typed modules: pose, camera, hands, readiness, input, consent, hold, rest,
stool, the held afterglow presentation, aftercare, handover, integrations and the optional VR
module. The body session is the act's single body surface and owns the presentation the body
carries: face, reactions, kiss, wings and the per-act voice. The summary is a plain grader Finish
calls, not a part; the aftercare beat is a short-lived node that outlives the Act. Parts expose
explicit `update`/`present` entry points and declare no engine frame callback.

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
