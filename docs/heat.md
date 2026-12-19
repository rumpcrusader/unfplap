# Heat

The optional cycle is one node per live adult mare. It answers `phase()` for the roster's initiative
and the Act, and it owns the idle wink and resting-openness schedule. Each leaves as a push the
roster wires to the mare anatomy node: `wink_ready(beats)` for one scheduled burst,
`rest_changed(open)` when the phase changes the resting openness. Heat never calls an anatomy node
itself, and anatomy never reads Heat.

The cycle is on by default; switching it off leaves every mare out of heat. It changes timing,
willingness and dialogue only; it has no pregnancy and no other node. A debug override is honoured
whether the feature is on or off.
