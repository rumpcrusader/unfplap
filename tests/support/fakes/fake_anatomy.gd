extends RefCounted
## The anatomy players a stage suite drives: her recording node, his recording node, the locator
## that hands them over and the meter the stage copies a frame from.

const Anatomy := preload("res://mods/unfplap/anatomy/api.gd")
const MARE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const ANON := preload("res://mods/unfplap/anatomy/anon/node.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")


## Her live node as the stage sees it: every act verb is recorded, never built.
class FakeMare extends MARE:
	var begins := 0
	var ends := 0
	var thrusts: Array = []
	var params: Array = []
	var clears := 0
	var winks: Array[int] = []
	var fluids: Array = []
	var reacts := 0
	var pose_frames: Array = []
	var point_now := Vector3(1.0, 2.0, 3.0)
	var anus_now := Vector3(4.0, 5.0, 6.0)
	var vulva_now := Vector3(7.0, 8.0, 9.0)
	var axis_now := Vector3(0.0, 0.0, 1.0)

	func _init() -> void:
		pass

	func begin_act() -> void:
		begins += 1

	func end_act() -> void:
		ends += 1

	func thrust(opening: Opening, depth: float, shaft_radius: float) -> void:
		thrusts.append([opening, depth, shaft_radius])

	func set_penetration_params(pivot: Vector3, axis: Vector3, length: float,
			radii: PackedFloat32Array) -> void:
		params.append([pivot, axis, length, radii])

	func clear_penetration_params() -> void:
		clears += 1

	func opening_point() -> Vector3:
		return point_now

	func anus_point() -> Vector3:
		return anus_now

	func vulva_point() -> Vector3:
		return vulva_now

	func opening_axis() -> Vector3:
		return axis_now

	func wink(beats: int) -> void:
		winks.append(beats)

	func fluid_burst(point: Vector3, direction: Vector3) -> void:
		fluids.append([point, direction])

	func react() -> void:
		reacts += 1

	func set_pose_frame(family: String, bed_frame: Variant = null, trim := "") -> void:
		pose_frames.append([family, bed_frame, trim])


## His live node: the part's own reads and the aim/track/throb writes are recorded.
class FakeAnon extends ANON:
	var enters := 0
	var exits := 0
	var resets := 0
	var showing_now := true
	var root := Vector3(0.0, 0.0, 0.0)
	var tip := Vector3(0.0, 0.0, 0.2)
	var tip_now := Vector3(0.0, 0.0, 0.2)
	var radii := PackedFloat32Array([0.03, 0.03])
	var girth := 0.03
	var tracks: Array = []
	var aims: Array = []
	var throbs: Array[float] = []

	func _init() -> void:
		pass

	func enter_act() -> void:
		enters += 1

	func exit_act() -> void:
		exits += 1

	func reset_pelvis() -> void:
		resets += 1

	func showing() -> bool:
		return showing_now

	func root_now() -> Vector3:
		return root

	func tip_world() -> Vector3:
		return tip

	func tip_center() -> Vector3:
		return tip_now

	func shaft_radii() -> PackedFloat32Array:
		return radii

	func girth_at(_point: Vector3) -> float:
		return girth

	func track(target: Vector3, rear: Vector3, penetration_m: float, delta: float) -> void:
		tracks.append([target, rear, penetration_m, delta])

	func set_aim(normal: Vector3, opening: Vector3, pitch := 0.0) -> void:
		aims.append([normal, opening, pitch])

	func set_throb(scale: float) -> void:
		throbs.append(scale)


## The locator the stage resolves through; returns the fixture's fakes.
class FakeAnatomy extends Anatomy:
	var mare_value: MARE = null
	var player_value: ANON = null

	func mare(_body: BODY) -> MARE:
		return mare_value

	func player(_player: PLAYER_BODY) -> ANON:
		return player_value


## The meter values the stage copies into its own frame record.
class Metered extends READINESS:
	var live_depth := 0.0
	var live_penetration := 0.0

	func _init() -> void:
		pass

	func depth() -> float:
		return live_depth

	func penetration_m() -> float:
		return live_penetration
