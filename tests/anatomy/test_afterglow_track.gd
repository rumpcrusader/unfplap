extends "res://mods/unfplap/tests/support/suite.gd"
## The held afterglow tracks the part the way its pose does: a bed afterglow rides her lips on the
## bed holder, so his body keeps its authored pose, while a standing afterglow keeps the attached
## alignment on his Hips and a mouth anchor never takes the bed holder.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_afterglow_track.gd

const ACT := preload("res://mods/unfplap/anatomy/act.gd")
const ANATOMY := preload("res://mods/unfplap/anatomy/core.gd")
const RIG := preload("res://mods/unfplap/anatomy/rig.gd")
const PLAYER_PART := preload("res://mods/unfplap/anatomy/player.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")



class FakePart extends "res://mods/unfplap/anatomy/player.gd":
	var showing_value := true

	func showing() -> bool:
		return showing_value

	func set_aim(normal: Vector3, opening: Vector3, pitch := 0.0) -> void:
		aim_normal = normal
		aim_opening = opening
		aim_pitch_deg = pitch

	func set_bed_inset(metres: float) -> void:
		bed_inset_m = metres


class FakeAnatomy extends "res://mods/unfplap/anatomy/controller.gd":
	var mesh: MeshInstance3D
	var opening := Vector3(0.0, 0.5, 1.0)
	var rear := Vector3(0.0, 0.0, 1.0)
	var part_node: PLAYER_PART
	var tracks: Array = []

	func part() -> PLAYER_PART:
		return part_node

	func player_track(target: Vector3, rear_axis: Vector3, up: Vector3, bed: bool,
			penetration_m: float, delta: float, mare_anchor: Node3D, attached := true) -> void:
		tracks.append({
			"target": target,
			"rear": rear_axis,
			"up": up,
			"bed": bed,
			"penetration_m": penetration_m,
			"delta": delta,
			"mare_anchor": mare_anchor,
			"attached": attached,
		})

	func winking_mesh() -> MeshInstance3D:
		return mesh

	func hole_point(_mix := 0.0) -> Vector3:
		return opening

	func hole_rear(_mix := 0.0) -> Vector3:
		return rear
	func animate(_value: float, _seconds: float) -> void:
		pass

	func clear_shaft() -> void:
		pass


class FakePony extends Node3D:
	pass

## One tick on a fake rig. Returns the act, anatomy and part for assertions.
func _afterglow_tick(pose_id: String) -> Array:
	var pony := FakePony.new()
	var anatomy := FakeAnatomy.new()
	var mesh := MeshInstance3D.new()
	var holder := Node3D.new()
	anatomy.add_child(holder)
	holder.add_child(mesh)
	var part := FakePart.new()
	root.add_child(pony)
	anatomy.set_process(false)
	root.add_child(anatomy)
	root.add_child(part)
	anatomy.mesh = mesh
	anatomy.part_node = part
	var act: Node = ACT.new()
	root.add_child(act)
	act.call("setup", pony, anatomy, RIG.new(), Callable())
	var view := ANATOMY.PoseView.new()
	view.family = "bed" if pose_id == CATALOG.MISSIONARY else "standing"
	view.frame = "bed" if pose_id == CATALOG.MISSIONARY else "ground"
	var stage := ANATOMY.ActStage.new()
	stage.phase = ANATOMY.Phase.AFTERGLOW
	act.call("set_view", view)
	act.call("stage", 0.25, stage)
	return [act, anatomy, part]


func run() -> void:
	var rig := _afterglow_tick(CATALOG.MISSIONARY)
	var act: Node = rig[0]
	var anatomy: FakeAnatomy = rig[1]
	var part: FakePart = rig[2]
	check(anatomy.tracks.size() == 1, "the afterglow tracks the part once")
	if anatomy.tracks.size() == 1:
		var track: Dictionary = anatomy.tracks[0]
		check(bool(track["bed"]), "the bed afterglow rides her lips on the bed holder")
		check(bool(track["attached"]), "the afterglow tracks the attached part")
		check((track["target"] as Vector3).is_equal_approx(Vector3(0.0, 0.5, 1.0)),
			"the afterglow tracks the live opening")
		check((track["rear"] as Vector3).is_equal_approx(Vector3(0.0, 0.0, 1.0)),
			"the afterglow passes the opening's rear axis")
		check(near(float(track["penetration_m"]), 0.0),
			"the afterglow rests the part at her entrance")
		check(part.aim_opening.is_equal_approx(Vector3(0.0, 0.5, 1.0)),
			"the part aims at the live opening")
		check(part.aim_normal.is_equal_approx(Vector3(0.0, 0.0, 1.0)),
			"the part aims along the resolved opening normal")
		check(is_zero_approx(part.aim_pitch_deg), "the afterglow clears the anal aim tilt")
		check(near(part.bed_inset_m, C.part_inset_m),
			"the held bed act keeps the missionary inset")
	act.call("teardown")
	act.free()
	anatomy.free()
	part.free()

	var standing := _afterglow_tick(CATALOG.STANDING)
	var standing_act: Node = standing[0]
	var standing_anatomy: FakeAnatomy = standing[1]
	var standing_part: FakePart = standing[2]
	check(is_zero_approx(standing_part.bed_inset_m),
		"a standing afterglow clears the missionary inset")
	if standing_anatomy.tracks.size() == 1:
		check(not bool(standing_anatomy.tracks[0]["bed"]),
			"a standing afterglow keeps the attached alignment")
	standing_act.call("teardown")
	standing_act.free()

	# The oral afterglow keeps the mouth anchor only while the pose view still holds the mouth
	# contact; the runtime releases it on the afterglow entry, and the part returns to the opening.
	var oral_rig := _afterglow_tick(CATALOG.STANDING)
	var oral_act: Node = oral_rig[0]
	var oral_anatomy: FakeAnatomy = oral_rig[1]
	var oral_part: FakePart = oral_rig[2]
	var oral_view := ANATOMY.PoseView.new()
	oral_view.family = "standing"
	oral_view.contact_kind = "mouth"
	oral_view.contact_target = Vector3(0.3, 0.9, 1.1)
	var oral_stage := ANATOMY.ActStage.new()
	oral_stage.phase = ANATOMY.Phase.AFTERGLOW
	oral_anatomy.tracks.clear()
	oral_act.call("set_view", oral_view)
	oral_act.call("stage", 0.25, oral_stage)
	check(oral_anatomy.tracks.size() == 1, "the oral afterglow tracks the part once")
	if oral_anatomy.tracks.size() == 1:
		var oral_track: Dictionary = oral_anatomy.tracks[0]
		check((oral_track["target"] as Vector3).is_equal_approx(oral_view.contact_target),
			"the oral afterglow tracks the pose view's mouth anchor")
		check((oral_track["rear"] as Vector3).is_zero_approx(),
			"the mouth anchor drops the vulva rear axis")
		check(oral_part.aim_opening.is_equal_approx(oral_view.contact_target),
			"the oral part aims at the mouth anchor")
		check(oral_part.aim_normal.is_zero_approx(),
			"the mouth anchor uses the auto aim")
	check(not bool(oral_act.get("_anal")),
		"the mouth contact keeps the opening neutral")
	oral_view.contact_kind = "opening"
	oral_view.contact_target = Vector3.INF
	oral_anatomy.tracks.clear()
	oral_act.call("set_view", oral_view)
	oral_act.call("stage", 0.25, oral_stage)
	check(oral_anatomy.tracks.size() == 1, "the released afterglow tracks the part once")
	if oral_anatomy.tracks.size() == 1:
		var released: Dictionary = oral_anatomy.tracks[0]
		check((released["target"] as Vector3).is_equal_approx(Vector3(0.0, 0.5, 1.0)),
			"the released afterglow returns to the opening")
	oral_act.call("teardown")
	oral_act.free()
	oral_anatomy.free()
	oral_part.free()

	# A bed mouth anchor never takes the bed holder: a mouth contact carries no rear axis.
	var bed_mouth := _afterglow_tick(CATALOG.MISSIONARY)
	var mouth_act: Node = bed_mouth[0]
	var mouth_anatomy: FakeAnatomy = bed_mouth[1]
	var mouth_view := ANATOMY.PoseView.new()
	mouth_view.family = "bed"
	mouth_view.frame = "bed"
	mouth_view.contact_kind = "mouth"
	mouth_view.contact_target = Vector3(0.2, 0.8, 1.0)
	mouth_anatomy.tracks.clear()
	mouth_act.call("set_view", mouth_view)
	var mouth_stage := ANATOMY.ActStage.new()
	mouth_stage.phase = ANATOMY.Phase.AFTERGLOW
	mouth_act.call("stage", 0.25, mouth_stage)
	if mouth_anatomy.tracks.size() == 1:
		check(not bool(mouth_anatomy.tracks[0]["bed"]),
			"a bed mouth contact keeps the attached alignment")
	mouth_act.call("teardown")
	mouth_act.free()
	mouth_anatomy.free()

	finish()