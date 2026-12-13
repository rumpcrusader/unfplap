extends "res://mods/unfplap/tests/support/suite.gd"
## The held afterglow in the Act's anatomy stage: both families keep the attached alignment on his
## Hips — the bed pose carries its own part inset — and the mouth contact aims at the pose's mouth
## point instead of her opening. The shell is relaxed throughout and the stage runs no wink.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_afterglow_track.gd

const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const ANATOMY_CORE := preload("res://mods/unfplap/anatomy/core.gd")
const MARE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const ANON := preload("res://mods/unfplap/anatomy/anon/node.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

## The fake nodes this suite creates; the stage never owns or frees the real roster's nodes.
var _owned: Array[Node] = []


class FakeMare extends MARE:
	var thrusts: Array = []
	var clears := 0
	var point_now := Vector3(0.0, 0.5, 1.0)
	var axis_now := Vector3(0.0, 0.0, 1.0)
	var winks: Array[int] = []

	func _init() -> void:
		pass

	func begin_act() -> void:
		pass

	func end_act() -> void:
		pass

	func thrust(opening: Opening, depth: float, penetration_m: float,
			shaft_radius: float) -> void:
		thrusts.append([opening, depth, penetration_m, shaft_radius])

	func set_penetration_params(_pivot: Vector3, _axis: Vector3, _length: float,
			_radii: PackedFloat32Array) -> void:
		pass

	func clear_penetration_params() -> void:
		clears += 1

	func opening_point() -> Vector3:
		return point_now

	func opening_axis() -> Vector3:
		return axis_now

	func wink(beats: int) -> void:
		winks.append(beats)

	func fluid_burst(_point: Vector3, _direction: Vector3) -> void:
		pass

	func set_pose_frame(_family: String, _bed_frame: Variant = null) -> void:
		pass


class FakeAnon extends ANON:
	var showing_now := true
	var tracks: Array = []
	var aims: Array = []
	var beds: Array[bool] = []
	var throbs: Array[float] = []
	var enters := 0
	var exits := 0

	func _init() -> void:
		pass

	func showing() -> bool:
		return showing_now

	func enter_act() -> void:
		enters += 1

	func exit_act() -> void:
		exits += 1

	func reset_pelvis() -> void:
		pass

	func root_now() -> Vector3:
		return Vector3.ZERO

	func tip_world() -> Vector3:
		return Vector3(0.0, 0.0, 0.2)

	func tip_center() -> Vector3:
		return Vector3.INF

	func shaft_radii() -> PackedFloat32Array:
		return PackedFloat32Array([0.03])

	func girth_at(_point: Vector3) -> float:
		return 0.03

	func track(target: Vector3, rear: Vector3, penetration_m: float, delta: float) -> void:
		tracks.append([target, rear, penetration_m, delta])

	func set_aim(normal: Vector3, opening: Vector3, pitch := 0.0) -> void:
		aims.append([normal, opening, pitch])

	func set_bed_pose(bed: bool) -> void:
		beds.append(bed)

	func set_throb(scale: float) -> void:
		throbs.append(scale)


class FakeCore extends ANATOMY_CORE:
	var mare_value: MARE = null
	var player_value: ANON = null

	func mare(_body: BODY) -> MARE:
		return mare_value

	func player(_player: PLAYER_BODY) -> ANON:
		return player_value


class Metered extends READINESS:
	func _init() -> void:
		pass

	func depth() -> float:
		return 0.5

	func penetration_m() -> float:
		return 0.1


func run() -> void:
	var bed := _staged(CATALOG.MISSIONARY, "body")
	_check_bed(bed)
	var standing := _staged(CATALOG.STANDING, "body")
	_check_standing(standing)
	var mouth := _staged(CATALOG.STANDING, "mouth")
	_check_mouth(mouth)
	_check_face()
	finish()


func teardown() -> void:
	for node: Node in _owned:
		if is_instance_valid(node):
			node.free()
	_owned.clear()


## One afterglow tick on a fresh stage and its recording nodes.
func _staged(pose_id: String, contact: String) -> Array:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	_owned.append(mare)
	_owned.append(anon)
	var ctx := T.Context.new()
	ctx.readiness = Metered.new()
	var core := FakeCore.new()
	core.mare_value = mare
	core.player_value = anon
	_owned.append(core)
	var stage := STAGE.new()
	stage.bind(ctx)
	stage.bind_anatomy(core)
	ctx.anatomy_stage = stage
	stage.enter("bed" if pose_id == CATALOG.MISSIONARY else "standing")
	var view := STAGE.PoseView.new()
	view.family = "bed" if pose_id == CATALOG.MISSIONARY else "standing"
	view.frame = "bed" if pose_id == CATALOG.MISSIONARY else "ground"
	view.contact_kind = contact
	view.contact_target = Vector3.INF
	stage.step(0.25, view, "Afterglow", false)
	return [stage, mare, anon, view, ctx]


func _check_bed(rig: Array) -> void:
	var stage: STAGE = rig[0]
	var mare: FakeMare = rig[1]
	var anon: FakeAnon = rig[2]
	check_eq(int((mare.thrusts[0] as Array)[0]), MARE.Opening.NONE,
		"the held afterglow relaxes the shell")
	check_eq(mare.clears, 1, "the held afterglow drops the shaft mask")
	check_eq(anon.tracks.size(), 1, "the afterglow tracks the part once")
	var track: Array = anon.tracks[0]
	check((track[0] as Vector3).is_equal_approx(mare.point_now),
		"the afterglow tracks the live opening")
	check((track[1] as Vector3).is_equal_approx(mare.axis_now),
		"the afterglow passes the opening's rear axis")
	check_approx(float(track[2]), 0.0, "the afterglow rests the part at her entrance")
	check((anon.aims[0][1] as Vector3).is_equal_approx(mare.point_now),
		"the part aims at the live opening")
	check((anon.aims[0][0] as Vector3).is_equal_approx(mare.axis_now),
		"the part aims along the resolved opening normal")
	check(is_zero_approx(float(anon.aims[0][2])), "the afterglow clears the anal aim tilt")
	check_eq(anon.beds, [true], "the held bed act keeps the missionary bed pose")
	check_eq(anon.throbs, [0.0], "the afterglow silences the beat")
	check_empty(mare.winks, "the afterglow runs no stage wink")
	check(stage.opening().is_equal_approx(mare.point_now), "the stage keeps her opening")


func _check_standing(rig: Array) -> void:
	var anon: FakeAnon = rig[2]
	check_eq(anon.beds, [false], "a standing afterglow clears the bed pose")
	check((anon.tracks[0][0] as Vector3).is_equal_approx((rig[1] as FakeMare).point_now),
		"a standing afterglow keeps the attached alignment")


func _check_mouth(rig: Array) -> void:
	var mare: FakeMare = rig[1]
	var anon: FakeAnon = rig[2]
	var view: STAGE.PoseView = rig[3]
	var ctx: T.Context = rig[4]
	view.contact_target = Vector3(0.3, 0.9, 1.1)
	(rig[0] as STAGE).step(0.25, view, "Afterglow", false)
	check_not_null(ctx, "the mouth afterglow keeps its context")
	check_eq(int((mare.thrusts[mare.thrusts.size() - 1] as Array)[0]), MARE.Opening.NONE,
		"the mouth afterglow still relaxes the shell")
	var track: Array = anon.tracks[anon.tracks.size() - 1]
	check((track[0] as Vector3).is_equal_approx(view.contact_target),
		"the mouth afterglow tracks the pose view's mouth anchor")
	check((track[1] as Vector3).is_zero_approx(), "the mouth anchor drops the vulva rear axis")
	check((anon.aims[anon.aims.size() - 1][0] as Vector3).is_zero_approx(),
		"the mouth anchor uses the auto aim")


## A face afterglow parks the part and never tracks it.
func _check_face() -> void:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	_owned.append(mare)
	_owned.append(anon)
	var ctx := T.Context.new()
	ctx.readiness = Metered.new()
	var core := FakeCore.new()
	core.mare_value = mare
	core.player_value = anon
	_owned.append(core)
	var stage := STAGE.new()
	stage.bind(ctx)
	stage.bind_anatomy(core)
	ctx.anatomy_stage = stage
	stage.enter("bed")
	var view := STAGE.PoseView.new()
	view.family = "bed"
	view.frame = "bed"
	view.contact_kind = "face"
	stage.step(0.25, view, "Afterglow", false)
	check_eq(anon.exits, 1, "a face afterglow parks the part once")
	check_empty(anon.tracks, "a face afterglow never tracks the part")
	check_eq(int((mare.thrusts[0] as Array)[0]), MARE.Opening.NONE,
		"a face afterglow relaxes the shell")
