extends RefCounted
## The authored wing-tuck rows: the wing bone names and their raw offset quaternions, in the
## document's order. The game boundary fills it and the standing wing pose composes each offset
## with its bone's rest rotation.

## Wing bone names, paired with `rotations` by index.
var names: PackedStringArray = PackedStringArray()
## The authored offset quaternion for the same index.
var rotations: Array[Quaternion] = []
