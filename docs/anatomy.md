# Anatomy

The optional anatomy layer is a per-body presentation leaf: a locator over two node contracts. It
never replaces a pony's body or rig, and it owns no act, heat, tail or garment concept. A vetoed
anatomy target has no node and no part; the mode decides whether a target gets a node at all and,
when it does, whether her mesh is attached and shown.

## The locator

The locator answers the typed mare node for one body and the typed player node for one player body.
It holds no per-mare state and no gate of its own: the roster's node is the membership, so a mare has
anatomy exactly when the roster attached her node, and freeing that node withdraws her part. The
roster attaches one only while the anatomy mode is on, so a Never mode leaves her without a node,
a controller or a fitted part. The locator caches no mare node; a hot consumer caches the node it
resolved and drops it with the body change. The one lifecycle it owns is the player node, created
with his body and freed with it; a mode that turns the feature off drops his part while the node
stays.

## The mare node

The mare node is attached to every adult anatomy target with `pony_hips`, including mares added by
other mods, while the anatomy mode is on. It owns her one controller and the Surface handle the
clothing reads, fits against her current form, and revises that fit in place when the same body
takes a new form. The identity handle it is presented with is the one whose form her part measures,
so a provider form that arrives before or after the node still lands on her first appearance; a
body with no provider form keeps its own default. The controller works only while her part is shown
or an act is presented: a hidden mare keeps a slow visibility probe, so the far LOD and act-only
mode stop her coat, placement and coat-line work as well as the drawing. A body that a change
replaces ends the node built for it: the part is released at once and the roster withdraws the node
with the body it left.

Its behaviour is purpose-neutral: begin and end a presented act edge, thrust one opening with the
depth and shaft radius the act measured, publish or clear the shaft mask the shell shapes against,
read the live opening point, her anus and vulva points and the opening normal, play a wink train
or the idle resting openness, fire the fluid burst, and answer her entrance point and her surface.
The shell keeps the clitoris hooded at the act's resting openness and, on a wink, pushes its glans
out through the fold surface while the hood stays tucked, so it never sits half-retracted as a
bulb. No act type, phase, target or contact crosses that boundary, and the node reads no act and no
heat. Cross-mod wink and clench overrides are owner layers read through the extension registry;
they replace the applied amounts on the final blend-shape writes while the act and heat keep
driving the base underneath, and the node reports the applied amounts for a read.

The surface is the anatomy's own: the rest depth field, the coat-line frames, the transform, the mesh
and whether it is shown. Its field resolution is the caller's, because the clothing integration owns
the cloth's settings and asks for the grid it needs; anatomy keeps no garment concept and reads no
garment setting. A caller that changes the resolution asks the node to rebuild.

## The player node

The player node owns the human part directly, with no wrapper between the two. It builds the hidden
mesh, places and aims the part, tracks it to one target, carries the throb multiplier
the act writes and the pelvis handshake the pose body answers, and shows or hides the part at the act
edges. Its shader palette and the Rainbow cycle read the config: the pole and tip colours are set
from the settings, each shadow tone derives from its own colour, Rainbow advances its hue on the
part's own visible tick, and a palette edit reaches a live part without rebuilding its mesh. It
answers the act's typed reads — the root, the tip, the shaft profile and his girth at a
point — and a body with no part answers the quiet zero. Outside an act, an owner's extension record
may present the part at rest on his hips under the anatomy mode's gate (`always` shows it, `during
act only` hides it, `never` has no part), with its own throb tick and world transform; the act
always takes presentation back while it lives.

## The act split

The act owns the act. `act/anatomy_stage.gd` resolves both nodes at its enter and re-asks the
locator on a slow cadence while either is absent, so a replacement node that reaches the roster
after the act's swap grace still joins; it owns the phase, the contact and target rules, the
standing oral edge, the wink cadence and the one climax, and drives the nodes' neutral verbs in
the act's own order. Either node may be absent:
the pose, camera and shot keep their own paths, and the act runs unchanged without the anatomy. The
stage relaxes the shell with the none opening whenever nothing is thrust into it.

## Body, heat and tails

The body coat around her entrance follows the anatomy: it stretches as the lips part and a hole opens
behind them. The deform belongs to the body she draws, never to a wing or the dock. It follows only
the game's live near-LOD table: when the game retires or replaces a merged near mesh, the old
material is restored and the retired mesh stops being a deform target. The anatomy shell
follows the drawn coat's midline, so each cross-section bends and stretches with the carried line.
The coat line rebuilds from the skeleton's final modified pose on the first update of a rendered
frame; a duplicate update in that frame reuses the result instead of scanning the coat again. A
debug range limit keeps the line built and bent only near the camera; zero removes the limit.

Heat is the heat node's, pushed into the mare node: the roster wires its scheduled wink burst and its
resting openness to the node, and anatomy neither reads Heat nor polls it. Tails is the tails
service's, seated for every adult mare whether or not her anatomy is shown; anatomy does not seat,
hide or colour a tail.

Every node member that exists only for the debug panel is named `debug_*`, and a new one keeps that
prefix so the debug-only surface is visible at the call site.
