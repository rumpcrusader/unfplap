extends RefCounted
## The coat line's published frame table: the per-sample rest-to-live frames the anatomy shader
## bends with, so a worn garment can keep its lift on the same line. `anatomy/mare/coat/line.gd` fills
## it after the skeleton pose; the garment integration only reads it.
##
## It is rewritten in place, never storage: the coat line writes it and nothing reads it back into
## the line. Read `active` before the arrays.

## True while the line is enabled and has at least two samples.
var active := false
## Bumped whenever the line writes a new frame set, so a consumer can skip unchanged uniforms.
var revision := 0
## The padded per-sample basis columns and origin, anatomy-local.
var basis_x := PackedVector3Array()
var basis_y := PackedVector3Array()
var basis_z := PackedVector3Array()
var origin := PackedVector3Array()
## The live sample's local Y, for the garment shader's segment lookup.
var live_y := PackedFloat32Array()
