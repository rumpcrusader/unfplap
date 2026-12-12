# Anatomy and tail seating

The optional anatomy layer has two node contracts and one shared internal core. It never replaces
a pony's body or rig.

`anatomy/mare/node.gd` is attached to every adult identity with `pony_hips`, including mares added
by other mods. It presents the mare's part and owns the per-act handle, and reads the Heat node for
the idle wink and rest. `anatomy/anon/node.gd` is attached to the player body and presents the
player's part.

The shared `anatomy/` modules own the parts, placement, coat, garment hull and tail seat, and read
the shared body handle directly. The part-fit map is the body component's, because it measures the
body the part is worn on. They are internal modules, not a service. The roster decides who receives the mare node, and the
node's presence is the only answer; the body handle's transition decides the presented form.
The anatomy holds the shared body handle, so the form it fits against is the one the act reads.

A provider's form can be ready before the roster gives her the node. The node is presented with that
identity handle when it arrives, and again after a participation change recreates it, so a provider's
fit and tail are in place on her first appearance; a body with no provider form keeps its own
default.

The body coat around her entrance follows the anatomy: it stretches as the lips part and a hole
opens behind them. The deform belongs to the body she draws, never to a wing or the dock. The
anatomy shell follows the drawn coat's midline: each cross-section bends and stretches with the
line, so the pose that moves the coat carries the shell with it.

The anatomy is off when the feature is off: no node, no part. The act's body session binds both
nodes at Start and releases them at Finish.

Every core member that exists only for the debug panel is named `debug_*`, and a new one keeps
that prefix so the debug-only surface is visible at the call site.
