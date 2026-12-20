# Mod integrations

The integrations service is the optional bridge to other installed mods. It is a Core service with
world lifetime. It presents another mod's reactions through the act without changing that mod,
lists every supported integration in its own settings tab whether or not the other mod is installed,
and owns the shipped changelings body-change layer.

## Catalog and tab

The catalog is the single source for the tab: a mod's identity, the version it was verified with
and its feature names. A verified version is the oldest installed version its bridge runs with; a
newer version of the same pack runs as well, and the tab still reports neither the installed
version nor a mismatch. Each section is collapsible, and the tab's one Debug block carries the
garment field rows and the Lively Manes and Tails controls.

Every optional bridge reads the registry's stable pack rows and runs only while its pack is active
at a readable version no older than the verified one. A missing, switched-off, older or unreadable
pack leaves that bridge off without a partial apply; the act, the world adapter and the body-change
provider each check before their first write.

## Direct bridge

The act's integrations part is the one seam. It calls the Kissing bridge at start, on every live
tick, at the afterglow and on the one reset the act end and a feature-off share, in the act's fixed
order. The bridge owns the other mod's field names, its node lookups, the values it saves before
its first write and the restore, so the act end and a feature-off put back exactly what the act
wrote. It also owns the policy that turns the act's readiness into Kissing's level.

The Beat hold belongs to the act: the seam takes the shared act-level excitement hold when the
bridge starts and gives it back on stop or reset, so the kiss and the act can hold it together and
only the last release restores the original pause. The bridge only says that it wants the hold.
The seam also forwards every non-quiet thrust to the Lively Manes and Tails bridge.

The Kissing bridge, the changeling wing helper and the Lively Manes and Tails bridge are the
service's public per-act extension: the act composes them, while their own field names, node
lookups and restores stay private. A future per-act integration is another bridge and one call in
the same seam, not a catalog row.

## Kissing

The Kissing bridge keeps the other mod's build-up under act control and suppresses the game's own
burst excitement. At start it clears the pending excitement and suppresses the optional fidgets;
the seam takes the shared hold. Below the close band the target level is zero. Once she is close
and a real stroke landed inside the grace, the target ramps with readiness toward a cap read from
her own stage, and the bridge eases her level toward it. When the player stops stroking the target
falls and the level fades. The held cause stays only while the level is above rest, and the afterglow
lets the other mod's own hold and fade run. A climax pins the target at the cap, so the reaction
stays fully active for her bond even while the player keeps thrusting. An Affection kiss keeps its
own cause, and act control resumes after it.

The optional fidgets stay suppressed through the act because they move the skeleton root or lift a
planted hoof; her climax restores them for its duration and they are suppressed again afterwards.
The horn, wing and earth-pony tail/ear families are the reactions in scope, and the act's own wing
controller creates the open-wing node the shiver needs.

## Lively Manes and Tails

The Lively Manes and Tails bridge drives the pack's reactions through an act without editing the
pack. On each non-quiet thrust it asks the pack's existing forced tail motion to swish and fires
the act's own mane and tail springs, which bend their chains progressively from the planted root
toward the tips and carry displacement from one thrust into the next while the body's neck and
head stay still. The tail spring runs after the act's tail pose and the pack's tail layer, so it
composes with the standing aside or bed lay; quiet mouth and face contacts skip the reactions. The
bridge runs only while the pack is active at its verified build with its mane setting on, the act
has a live body and the debug thrust switch is on, and debug controls tune the pack motion choice,
mane bend pattern and the springs' strength and duration. A missing, older or switched-off pack
leaves the reactions alone. The bridge writes nothing to the pack and has nothing to restore at
act end. At the act boundaries the bridge also keeps the pack's existing mane chains on her hair
skeleton's current modifier mode: Lively copies that mode only when it builds a chain, so a chain
built while the body was parked could otherwise stay manual after the hair skeleton resumes. It
follows the parent's mode instead of forcing one, and leaves unrelated skeletons alone. A borrowed
body is kept out of the pack's mane-chain builder before its first pass, since that build scans and
re-skins the whole hair mesh on the main thread; the pack's tail layer still runs on the body.

## Pantyhose and Panties

The garment module is world-side: it lifts a worn piece over the anatomy and carries the coat's own
rump wobble into the cloth. Her wobble follows the coat whenever she is near, even while an act-only
anatomy is hidden; only the lift needs the shown anatomy. The lift samples a shared depth field of
the anatomy at rest. It follows
the coat line the anatomy follows: the cloth's live point is mapped back through the line's frames,
the field is sampled there, and the lift is mapped forward on the same line, so a moving coat takes
the cloth with it. The field covers the closed body only, so the opened shapes would show through
the cloth; the piece is gone by then because the act takes it off. While the pony is within the
game's far LOD, the adapter updates the hull transform, the line and every per-node uniform each
frame; a farther piece rests with its original material, and the per-frame pass stops while the pack
is inactive. It re-discovers the worn nodes on a slower fallback, and overrides only the worn node,
so two mares never share a transform or a line. When neither the lift nor the wobble needs the
copied shader, the original material comes back.

Cloth jiggle follows the game's own wobble rather than running a second simulator. It reads the
live field from the first reference pair that carries one and whose mesh is visible, otherwise from
the game body, otherwise from the first pair with a live field. A missing field, a hidden mesh or a
non-positive amount leaves the cloth rigid with its lift. The copied shaders run the coat's own
spring, ripple and vertical bob on the cloth after the lift, and the bob follows the body's up
rather than a trimmed piece's own axis. The six per-node jiggle uniforms and the ten hull uniforms
fill the shader's instance-uniform budget exactly, so a new per-node value has to be packed into an
existing one; the coat line frames travel as regular per-material uniforms, one copied material per
pony.

At act start the module reads what she wears from the pack and sends the game's own take-off action
through the director, falling back to the wardrobe calls when that path is unavailable. She stays
undressed afterwards: the adapter restores nothing at the act end. A missing wardrobe, pony id or
worn piece is a quiet no-op, a renamed pack shader is left alone and logged once, and the pack is
never edited.

## Queen Chrysalis

The changelings module is a body-change provider for the pack's queen under the same version gate.
It registers one provider layer with her profile and placement, without a settings row or a tab
section, and reports her as an installed mare so the Characters selector can show her even while
she is away. Her own body gets
a princess-profile fit, the pack's ownership marker and the spring tail chain; a disguise borrows
the copied pony's fit and keeps the marker. A borrowed shape stays on the game's rig meshes like
her own body instead of building merged near or far meshes: its fresh geometry key would otherwise
pay the game's main-thread surface gather on first display, and the rig switches off as the new
body becomes ready before its first process. The marker matters because her hide pass removes
every mesh that lacks it: the anatomy carries it, and so do the act's split wing clones. The
anatomy's visibility poll stores the hidden state, so nothing re-shows it later. A source-owned tail is
wrapped by the adapter and moved by the resolved tail offset, while the act modifiers rotate and
restore the chain inside the wrapper.

The provider observes the pack's own state at its cadence and pushes a change; the base service
never polls. It captures the old body before the pack moves it, so an act can suspend on the body
it knows, and it re-prepares the new body once the shape is known. A young or male shape never
resumes the act. Her own change keeps the player's offer pending, and only a shape the player names
spends it. The reveal policy offers after a climax in her own form while no offer is pending, and
the requested reveal supplies the peak and the memory mark.

Her player words are text rules: a line selects a shape only when it is a whole name or carries an
imperative request, and any negation in the line beats the request phrase. A name mentioned inside
ordinary talk, a negated line and a description select nothing. The adapter refuses the shape she
already wears, herself, an ambiguous tie and a body it cannot copy, and answers a short note for
those; ordinary talk gets no note.

In a standing act her own body's wings are the act's one special wing shape. The act lowers them
from the folded rest pose out to her sides; the afterglow settles them back to folded. The act
drives the insect wings her own body already presents, and a borrowed shape or any other pony
keeps the stock wing presentation.

## Failure

An absent pack, a renamed node or a missing field is a quiet no-op, so a pack update cannot crash
the integration. An older pack is refused by the same version gate before any write, and a newer
one keeps working. The compatibility shaders are a copy of the pack look they were adapted from; a
changed or renamed pack shader is left alone. The module never edits the pack and needs no new
signal or rebuilt pack.
