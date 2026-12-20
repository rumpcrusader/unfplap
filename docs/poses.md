# Poses

`poses` is the pose service: it owns the pose definitions, their authored documents, the edge
definitions, the live per-act runtime and the per-pose presentation policy. It is Feature layer
and process lifetime; one live session exists per act.

## Definitions

A pose is one file under `poses/defs/`, extending the private pose driver base. The file owns its
identity, availability, scene and start policy, settings group, authored document, evaluator,
contact policy, hand path, modifier owners, camera values and presentation selectors. It does not
inherit another pose. The bed and standing routines sit under `poses/helpers/` and are composed
explicitly, so a pose file says which shared behaviour it runs.

The authored document sits beside the pose file and is the only data the pose reads for geometry,
shots, anchors and the act body. A pose that runs on another pose's document names that document
explicitly. A bed document with an authored Anon model pins its `start` shot's origin at that
Anon's authored eye; the authored lean travel is measured from that point.

## Transitions

A transition is one file under `poses/transitions/`, extending the private transition base. It
names its source and target, requirements, duration, easing and the channels it uses. A transition
with no live effect is not authored.

## Runtime

The service exposes one facade and a typed live handle. The Act starts a session with the
pose service's host record, drives the fixed step and render pass through the handle, and asks the
service for the published frame. Starting a pose constructs that pose's scope; the scope owns its
pose node, modifiers, contact driver, act-body adapter, space and placement, and its disposal is
the one exit path.

The live session owns the skeleton's modifier pass while the act presents. It holds the mare
skeleton manual, keeps that hold in a late physics step, and queues the frame's one modifier advance
at the end of the act render pass, after the camera and the state's own present. A bone write after
that advance is a second pass, and the pose, sway and coat work then run twice.

The Act never reads a transition document. A state asks the handle for the plan it needs, and the
presentation parts read the published frame. Each pose and transition has its own suite directory
under `tests/poses/`; the shared definition, asset, contact and runtime suites sit beside them.
