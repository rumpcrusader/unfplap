extends RefCounted
## The horizontal barycentric solve both part builders cast at a body. The solve is shared; each
## builder keeps its own triangle filter, search window, edge width and skin weights.

## `(u, v, w)` for triangle `(ia, ib, ic)` under `(x, z)`, or `(INF, INF, INF)` when outside.
## `slack` widens the edge test and `epsilon` guards a degenerate triangle.
static func hit(verts: PackedVector3Array, ia: int, ib: int, ic: int, x: float, z: float,
		slack: float, epsilon: float) -> Vector3:
	var a := verts[ia]
	var b := verts[ib]
	var c := verts[ic]
	# Barycentric in the horizontal plane.
	var v0 := Vector2(b.x - a.x, b.z - a.z)
	var v1 := Vector2(c.x - a.x, c.z - a.z)
	var v2 := Vector2(x - a.x, z - a.z)
	var den := v0.x * v1.y - v1.x * v0.y
	if absf(den) < epsilon:
		return Vector3(INF, INF, INF)
	var v := (v2.x * v1.y - v1.x * v2.y) / den
	var w := (v0.x * v2.y - v2.x * v0.y) / den
	var u := 1.0 - v - w
	if v < -slack or w < -slack or u < -slack:
		return Vector3(INF, INF, INF)
	return Vector3(u, v, w)
