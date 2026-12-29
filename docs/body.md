# Body

The body component under `body/` is one stable handle over a presented body that may change shape
or be replaced. The handle keeps the identity id, the current form and the one transition; the node
and its sub-views are read at use and are never cached by a consumer. A body that leaves the scene
leaves the handle live but unbound. The form the handle carries is part of the component: the act
and the body-change service read it from the component's public files, never from shared code.

There is one handle per presented entity. `Body.for_id` answers it from the caller's identity id,
node and form: the first ask creates the handle bound to that node, a later ask for the same id
moves it to the body presented now, and a null node revises the form in place. Nothing releases a
handle: it goes when its last holder does, so a body nobody drives keeps no component state. A
handle is createable for any entity the caller can name; it answers the flags her identity resource
carries but asks nothing about her roster row or her relationship, and it never reads the mares
service. An owner keeps the handle and passes it down. `Body.of` is for a reader that has only a
node and no owner handle; it resolves that identity handle and never retargets one, so a reader
that meets a replaced node cannot reset the presented body's form.

The act's body package under `act/body/` reads that handle; the body session owns the act's
release/rebuild verbs the handle's events name. The Act states ask the body session for its
presentation handle and the lifecycle verb they need; the shape conversation and the body-bound
parts read the stable handle directly. None of them retargets the handle or keeps a second form
store. The body-change service is the world-side provider registry and change driver: it turns a
provider's observation into `begin_transform`, `commit_transform` or `abort_transform` on the
identity handle, and it never resumes an act. The component owns the apply path and the one event
fan-out; a subscriber never sees a provider record or the old node.

## The handle and the session

`Body` is the mare's handle and `PlayerBody` the player's; both are the body component. Each
answers the current node, form, scale, transform, collision body and identity, and answers her
presented-body game reads directly. The mare handle also answers her identity flags, her identity
id and whether she is available — awake and not held — for the initiative and the Act. The
player handle answers whether an opaque presented token is his own body, so a mare-side gate can
exclude him without a node. It also answers the shared world-action busy read — the desktop
interaction gates together with the mod's flight, swim, menu, carry and inventory holds — so
player-side routes share one answer. The live player form and the player's own pony are resolved
through the game's form boundary, not a node name or a private driver field on the rig. The
handle also carries the wing view:
`Body.wings()` resolves her game wing node and the excitement Beat that owns the stock spread, and
drives both directly. The player handle carries the XR rig view: the standing VR act resolves the
avatar, headset camera, rig origin and tracked hands through it instead of searching the rig. It
also answers the desktop avatar's part skeleton and bare-leg presentation, the palm and eye offsets
and its presenting state, so the Anon pose and anatomy parts ask the body instead of walking the
avatar. It keeps two body notions apart: the
rig the game moves, and the body the world shows, which the handle presents. The desktop avatar is
neither: it is the AnonBody mesh the pose parts drive, and the handle answers it as its own read.
The world-side reader resolves the bound player with `PlayerBody.bound()`; the act builds its own
pair at start, because a mid-act player body change is not watched. One
body can buck another, and the handle owns the carry too: it answers whether the player's reach
already holds her and ends her hold interaction, and the act only decides when she uses them. It
also carries the world-visible flags the act sets
on her — the sex marker and the aftercare beat — so no part writes the game node's metadata
itself. Undressing her is the handle's job as well: a provider names the kinds, and the handle
finds the wardrobe, reads what it wants on her and has the remainder put back on. It writes her
velocity and re-arms the merged LOD after a shape change. It can also keep a body on the game's
rig meshes, switching off the merged near and far LOD before either is built; a provider uses that
when a borrowed body has no shared merged-mesh cache and its first gather would stall on the main
thread. The handle also carries the shape
gateway: the act's shape conversation asks it for the provider policy, the player line and the
request, and the body-change service installs the live implementation. The gateway exposes no
provider object and no change record. The handle announces the transition:
`will_transform` while the old node is still bound, `transformed` after the new one is presented,
`form_revised` for the same body's new form, and `transform_failed`/`lost` for the failure paths. A
subscriber reads `form()`/`node()` at use and never interprets a presented token.
The aftercare beat and the cuddle rejoin are attached to her body through the handle, which
keeps one instance per name. The node is the one escape hatch for a game API that structurally
needs it; it is guarded by the live answer and is never stored across a body change. A consumer
does not test the handle itself for validity, does not resolve her form from the roster and does
not read a provider record. Those are body-service questions.

`BodySession` is the act's body seam. It carries the stable mare and player handles and the ordered
body lifecycle: the prepare and enter, the one suspend, the resume on the new body, the same-body
refresh and the exit. The act node connects the handle's opaque events and queues them
for its own fixed step; the session applies the one suspend, the one resume and the same-body
refresh there. `BodyPresentation` is the one typed handle the states drive for the presentation
the body owns: face, reactions, kiss, wings and the per-act voice, with the fixed-step tick and
face write the states call. The session owns the ordered calls that put those modules on a body and
take them off, so the state code never holds a module or reaches into the body package. A new
body-bound system joins that package and its manifest; it does not grow a second session or a
second retarget path.

The Act still owns the per-frame order. The session adds one indirection per body verb, not a
frame: the states call the parts' ticks in the fixed step and their presents in the render pass in
the order they already do, and the body presentation's own tick and face write ride in the same
fixed step. The body's lifecycle phases are the act setup, the live act, the one suspend for a
change, the resume on the new body, and the one exit sequence. A same-body form revision refreshes
without a suspend.

## Presentation

The body owns face, reactions, kiss, wings and the per-act voice. Her expression controller,
dialogue face, held viseme and mouth anchor are the body's own face view; the act's face part and the
held post-act face ask her body for it, and the one-shot face serves a caller with no act. The view
holds a dialogue face only when no other owner holds one, and clears only the face it still owns; the
callers name the face, not the controller. It holds one viseme letter across a game speech stop and
measures her mouth anchor under her own nose, with the caller naming the offset the act needs;
`Body.mouth_point()` stays the stock affection read for a kiss, a touch or the camera. The same face
view owns the boop heart burst, including a burst moved to an authored origin, so the act names only
the point. The standing wing controller holds
both wings half-open and folds the near wing closed on the leaning side, completing the fold with
the kiss on its latched side. The states name the moment —
entry, an impact, the climax, the afterglow, a kiss start or the close — and call the presentation
verb; they never hold those modules or read their private state. The presentation modules own
their own values and their own debug reads. A glance wears the act's heart-eyed face; the face
reads that glance weight from the pose and releases it without taking the expression from a
spoken line. The missionary and cowgirl acts hold the same heart-eyed face — the game's
affectionate face with the mod's persistent heart shine and blush — through the active strokes; a
spoken line or a warning takes the face for its own hold and the heart eyes return after it, while
the climax and the post-act face keep their own policies.
Camera, hands and the pose stay Act parts with their own surfaces.

The body's physical parts are a separate passive sub-view: `BodyPhysical` resolves the body's node
each time it is asked and keeps no reference of its own, and it answers the passive raw game parts:
flank, touch, excitement, secondary and cuddling — the active marker and the live cuddle session's
enabled or blending state. The body handle answers the same cuddle question, so a world-side
consumer asks her body instead of peeking at metadata. The wing view stands beside it: it
drives her wing node and the excitement Beat that owns the stock spread directly, and a node of
another script reads as absent. It also returns the authored tuck rows the standing wing pose
composes. The flank and touch answers are the body's own typed view of the patch and the touch
body; the world service owns none. The flank view drives the stock jiggle, its radius and marks,
the quiet impact and the stock flank player, and the handle answers the rump anchor so the reaction
and audio parts read her body instead of the patch node. The same physical view answers whether a
real hand is petting her and which excitement Beat the act may hold; the handle answers the game
collision profile's floor clearance and capsule radius. `PlayerBody` carries the player-only
markers that belong to the rig, such as the kiss hold and the couch sleep. Flank and touch answers
are null when the raw game part is absent or stale; a caller guards the view instead of building
one from a raw node.

The coat query is a second passive view on the same handle. `Coat` answers where her coat is: the
nearest point and outward normal for a palm, the posed patch's frame, hull points and triangles, the
stock jiggle hit, the sphere fitted to the coat around an authored caress point, that sphere skinned
under the posed bones and the nearest point on her posed flank patch, so a hand asks her body for the
surface instead of reading a patch node or a mesh. The anatomy registers its
current and future coat and outline material pairs with this view, and the reaction part asks the
body to re-add them after the stock patch rebuilds its targets; the body never names the anatomy.
It composes the physical sub-view and follows the same retarget, keeping no node of its own.

The tail view is a third passive view. `Tail` answers where her tail is: the chain she carries — the
devkit hair tail or a fitted body tail — its root-first bones, the root an integration gave her,
the direction that root points, her dock, the dock's reference anchor and the vertical centre of
its cuff. It reads her body at use and follows a retarget, so a pose modifier asks the body for the
chain and the tails service asks it where the dock belongs instead of resolving a skeleton or a node
of its own. The view is passive: the game seats the tail and builds the dock, the tails service
overlays the mod's tail and dock placement and owns whether the dock is visible, and the seat
follows adulthood rather than the anatomy feature.

Which mesh and surface is her drawn coat is the coat module's other answer, and it is the one
place the coat looks inside the game's node tree. A source body may hide the game's `MareBody` and
draw its own, and the dresser puts the same coat shader on the folded wings and the dock, so a
named coat surface wins across the drawn meshes before any shader include is trusted. The coat
query, the anatomy patch and the coat line all take that answer instead of resolving a body of
their own. When the far LOD hides every body, a source body's coat still answers ahead of the
hidden game body it replaced.

## The body-bound parts

`Hold` and `Stool` hold the body handle and resolve the node through it. `PoseSession` is the one
body-bound part that keeps the presented body node, because the game's pose API writes it; the
body session re-points it at the suspend/resume seam. `Hands` keeps no body node: it is built with the
stable handle and re-resolves the player's hand driver and her coat paths at use,
and the body session clears its game holds at that seam and at the part exit. The act body
package's presentation modules cache nothing: they read `Body.node()`, `Body.wings()` or
`BodyPhysical` at use. The kept node is the same presented body the handle resolves, never a
second body source, and the rebuilt part reads it only after the re-point.

## Game access

`body/` is Core, so it reads the base game directly where it uses it; its presented-body reads do
not route through the world facade. The navigator view, the scene rest release, the bound player
resolution and the camera read still go through the world service. A direct read keeps the quiet
answer — a missing member is a typed zero, never an error.

## Raw access

The body component is the only owner of the raw presented node: it resolves the node, mesh,
skeleton, hair, dock and tail. Every other consumer asks the handle for the action or typed view it
needs; it does not call `node()`, `rig()`, `visible_body()` or `affection()` itself.
An integration that owns the name of a node on her body asks the handle for that named attachment.
The anatomy's coat patch is the one other reader of the presented node: it takes the game's merged
near-LOD table and palette paths because that table is the patch's input, and it never writes the
body. The tails service is the one other writer of her tail and dock: it reads the body's tail and
dock views and writes the hair link, the dock mesh and dock visibility through the handle. The act's
presentation package writes the handle but is held to the same read rule.

The body-access gate reports every raw access left in the mod and compares them with
`architecture/body_access.json`. The ledger is the migration list and may only shrink.

## Debug surface

Every public session member that exists only for debug starts with `debug_`. The production states
never call one; the debug actions and the suites do. The body modules keep their own debug methods
private unless they are on the session under that prefix, and the session's debug verbs are a
manifest: a new one is a deliberate addition, not an inferred public surface.

## Relationships and the deferral

The body session is what the act's anatomy stage and the per-act audio are rebound through; the
body-change service drives the handle's transition and `docs/anatomy.md`, `docs/audio.md` and
`docs/body_change.md` own their own policy. The world service still owns the scene views around
her, including the navigator lease, the rest release and the camera read; the body component owns
her presented-body reads and the player's. Kiss has its own document because its scoring and its
camera and expression owners span the act, the body and the camera.

A mid-act change of the player's body is not watched. `PlayerBody` can retarget its rig and its
visible body through its internal bind, but only `bound()` re-points the world-side handle: the act
assumes the player's body it started with. The mare's body is the one the service may replace.
