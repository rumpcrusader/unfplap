extends RefCounted
## The idle discovery pass behind the player's target: the pony in Anon's own bridal carry, the
## standing rump fan, the one pony lying in front of the eye and the pony sharing a seated Anon's
## couch.
##
## The pass reads the roster's act-ready rows only and never decides whether the scene allows the
## act; the target pipeline applies the filters. The fan is ordered nearest first because the
## standing case offers the first candidate whose rows pass.

const Body := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const RUMP_CONE := preload("res://mods/unfplap/shared/rump_cone.gd")
const Mares := preload("res://mods/unfplap/mares/api.gd")

## AnonPony's bed reach from the eye and the facing floor, matching the live lying sense.
const LYING_REACH_M := 3.2
const LYING_REACH_SQ := LYING_REACH_M * LYING_REACH_M
const LYING_DOT := 0.78


## The eye and its flat facing for one discovery pass. The camera answers when the game has one;
## Anon's own body is the fallback so a missing camera never hides the lying candidate.
class View extends RefCounted:
	var eye := Vector3.ZERO
	var forward := Vector3.FORWARD


static func view() -> View:
	var out := View.new()
	var camera := WORLD.camera()
	if is_instance_valid(camera):
		out.eye = camera.global_position
		out.forward = -camera.global_basis.z
		return out
	var player := WORLD.player_body()
	if is_instance_valid(player):
		out.eye = player.global_position + Vector3.UP * 1.4
		out.forward = -player.global_basis.z
	return out


## The standing fan: every act-ready pony in `stand` whose rump fan contains `eye`, nearest first.
func fan(mares: Mares, eye: Vector3) -> Array[Types.ActReady]:
	var out: Array[Types.ActReady] = []
	var distances: PackedFloat64Array = PackedFloat64Array()
	for row: Types.ActReady in mares.all_act_ready():
		var body: Node3D = row.body
		var handle := handle(row)
		if not is_instance_valid(body) or handle == null or _posture(handle) != "stand":
			continue
		var rump := RUMP_CONE.approx_point(body)
		if not RUMP_CONE.contains(body.global_basis.z, rump, eye):
			continue
		var dx := eye.x - rump.x
		var dz := eye.z - rump.z
		var reach_sq := dx * dx + dz * dz
		if reach_sq > RUMP_CONE.REACH_SQ:
			continue
		_insert(out, distances, row, reach_sq)
	return out


## The nearest pony already lying in front of the eye. The facing floor keeps a pony behind Anon
## out of it; distance breaks the tie, as the player's lying case names the nearest.
func lying(mares: Mares, view: View) -> Types.ActReady:
	var best: Types.ActReady = null
	var best_sq := LYING_REACH_SQ
	for row: Types.ActReady in mares.all_act_ready():
		var body: Node3D = row.body
		var handle := handle(row)
		if not is_instance_valid(body) or handle == null or _posture(handle) != "lie_down":
			continue
		var at := body.global_position + Vector3.UP * 0.5
		var to := at - view.eye
		var reach_sq := to.length_squared()
		if reach_sq > best_sq or reach_sq < 0.000001:
			continue
		if view.forward.dot(to / sqrt(reach_sq)) < LYING_DOT:
			continue
		best = row
		best_sq = reach_sq
	return best


## The pony lying in the seat beside a seated human Anon, or null without an occupied couch.
static func beside() -> Node3D:
	var seat: Node = PlayerBody.bound().seat()
	if not is_instance_valid(seat) or not seat.has_meta("couch"):
		return null
	var couch: Variant = seat.get_meta("couch")
	if not couch is Node or not is_instance_valid(couch):
		return null
	var partner: Variant = WORLD.bed(couch).couch_partner(seat)
	if not partner is Node3D or not is_instance_valid(partner):
		return null
	return partner as Node3D


## The pony Anon holds in the bridal carry, or null when his arms are empty.
static func carried() -> Node3D:
	return WORLD.affection().carried(WORLD.interactor())


## The body handle an act-ready row's initiator node holds, or null.
static func handle(row: Types.ActReady) -> Body:
	if row == null or not is_instance_valid(row.initiator):
		return null
	if not row.initiator.has_method("body"):
		return null
	return row.initiator.body() as Body


## Her requested posture; a body that keeps none answers "".
static func _posture(handle: Body) -> String:
	return handle.posture()


## Insert one row in distance order. The fan is small, so a shift beats a sort.
static func _insert(rows: Array[Types.ActReady], distances: PackedFloat64Array,
		row: Types.ActReady, distance: float) -> void:
	var at := rows.size()
	rows.append(row)
	distances.append(distance)
	while at > 0 and distances[at - 1] > distance:
		rows[at] = rows[at - 1]
		distances[at] = distances[at - 1]
		at -= 1
	rows[at] = row
	distances[at] = distance
