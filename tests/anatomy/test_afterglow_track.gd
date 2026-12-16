extends "res://mods/unfplap/tests/support/suite.gd"
## The held afterglow in the Act's anatomy stage: both families keep the attached alignment on his
## Hips — the bed pose carries its own part inset — and the mouth contact aims at the pose's mouth
## point instead of her opening. The shell is relaxed throughout and the stage runs no wink.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_afterglow_track.gd

const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const MARE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const FAKE_ANATOMY := preload("res://mods/unfplap/tests/support/fakes/fake_anatomy.gd")

const FakeAnatomy := FAKE_ANATOMY.FakeAnatomy

## The fake nodes this suite creates; the stage never owns or frees the real roster's nodes.
var _owned: Array[Node] = []


## Her node at this suite's own opening; the afterglow reads it as the live hole.
class FakeMare extends FAKE_ANATOMY.FakeMare:
	func _init() -> void:
		point_now = Vector3(0.0, 0.5, 1.0)


## His node with this suite's parted tip and single-radius part.
class FakeAnon extends FAKE_ANATOMY.FakeAnon:
	func _init() -> void:
		tip_now = Vector3.INF
		radii = PackedFloat32Array([0.03])


## The meter whose depth and penetration the stage copies into its frame record.
class Metered extends FAKE_ANATOMY.Metered:
	func _init() -> void:
		live_depth = 0.5
		live_penetration = 0.1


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


## The afterglow case bag: the meter and the stage the tracker reads.
class Fixture extends RefCounted:
	var readiness: Metered = null
	var anatomy_stage: Variant = null


## One afterglow tick on a fresh stage and its recording nodes.
func _staged(pose_id: String, contact: String) -> Array:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	_owned.append(mare)
	_owned.append(anon)
	var readiness := Metered.new()
	var anatomy := FakeAnatomy.new()
	anatomy.mare_value = mare
	anatomy.player_value = anon
	_owned.append(anatomy)
	var ctx := Fixture.new()
	ctx.readiness = readiness
	var stage := STAGE.new()
	_bind(stage, readiness)
	stage.bind_anatomy(anatomy)
	ctx.anatomy_stage = stage
	stage.enter("bed" if pose_id == CATALOG.MISSIONARY else "standing")
	var view := STAGE.PoseView.new()
	view.family = "bed" if pose_id == CATALOG.MISSIONARY else "standing"
	view.frame = "bed" if pose_id == CATALOG.MISSIONARY else "ground"
	view.contact_kind = contact
	view.contact_target = Vector3.INF
	stage.step(0.25, view, "Afterglow", false)
	return [stage, mare, anon, view, ctx]


## The typed handles the Act binds once the body parts exist; the afterglow reads the meter only.
func _bind(stage: STAGE, readiness: Metered) -> void:
	var body := Node3D.new()
	root.add_child(body)
	_owned.append(body)
	stage.bind_act(BODY.new(body, "afterglow_mare", null), PLAYER_BODY.new(), null, readiness,
		null, null, null, null)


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
	check_eq(anon.throbs, [0.0], "the afterglow silences the beat")
	check_empty(mare.winks, "the afterglow runs no stage wink")
	check(stage.opening().is_equal_approx(mare.point_now), "the stage keeps her opening")


func _check_standing(rig: Array) -> void:
	var anon: FakeAnon = rig[2]
	check((anon.tracks[0][0] as Vector3).is_equal_approx((rig[1] as FakeMare).point_now),
		"a standing afterglow keeps the attached alignment")


func _check_mouth(rig: Array) -> void:
	var mare: FakeMare = rig[1]
	var anon: FakeAnon = rig[2]
	var view: STAGE.PoseView = rig[3]
	var ctx: Fixture = rig[4]
	view.contact_target = Vector3(0.3, 0.9, 1.1)
	(rig[0] as STAGE).step(0.25, view, "Afterglow", false)
	check_not_null(ctx.readiness, "the mouth afterglow keeps the stage bound")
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
	var readiness := Metered.new()
	var anatomy := FakeAnatomy.new()
	anatomy.mare_value = mare
	anatomy.player_value = anon
	_owned.append(anatomy)
	var ctx := Fixture.new()
	ctx.readiness = readiness
	var stage := STAGE.new()
	_bind(stage, readiness)
	stage.bind_anatomy(anatomy)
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
