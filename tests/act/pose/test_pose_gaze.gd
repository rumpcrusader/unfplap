extends "res://mods/unfplap/tests/support/suite.gd"
## The missionary gaze frame: the native head bone carries the model's side axis on +Z, so the
## face forward must come from the mare model and the head rest, never from the bone's own +Z.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/pose/test_pose_gaze.gd

const RECIPE := preload("res://mods/unfplap/act/pose/missionary_recipe.gd")
const RIG := preload("res://mods/unfplap/act/pose/pose_rig.gd")
const DIAG := preload("res://mods/unfplap/act/pose/diagnostics.gd")
const PT := preload("res://mods/unfplap/act/pose/types.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const HYBRID := preload("res://world/characters/hybrid_mare/hybrid_mare.gd")


## The diagnostics module as the typed wrapper sees it; the wrapper must forward the gaze rows.
class FakeDiagnostics extends DIAG:
	func _init() -> void:
		pass

	func debug_gaze_rows() -> Array[String]:
		return ["gaze-row"]


## A pony with the pivot the face axes read; the skeleton's head rest is turned a quarter turn so
## its bone +Z is the model's side, exactly like the shipped rig.
class FakeMare extends Node3D:
	var pivot: Node3D = null


func run() -> void:
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	root.add_child(sk)
	var armature := sk.add_bone("Armature")
	sk.set_bone_parent(armature, -1)
	sk.set_bone_rest(armature, Transform3D.IDENTITY)
	var neck1 := sk.add_bone("pony_neck1")
	sk.set_bone_parent(neck1, armature)
	sk.set_bone_rest(neck1, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 0.0)))
	var neck2 := sk.add_bone("pony_neck2")
	sk.set_bone_parent(neck2, neck1)
	sk.set_bone_rest(neck2, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.15, 0.0)))
	var head := sk.add_bone("pony_head")
	sk.set_bone_parent(head, neck2)
	# The shipped native head rest turns the model's forward onto the bone's side.
	sk.set_bone_rest(head, Transform3D(Basis(Vector3.UP, PI * 0.5),
		Vector3(0.0, 0.12, 0.0)))
	sk.reset_bone_poses()
	var mare := FakeMare.new()
	mare.name = "Mare"
	root.add_child(mare)
	mare.pivot = Node3D.new()
	mare.pivot.name = "Pivot"
	mare.add_child(mare.pivot)
	var rig := RIG.new()
	rig.cache(mare, sk)
	var raw := (sk.global_transform * sk.get_bone_global_pose(head)).basis.z.normalized()
	check(raw.dot(Vector3.RIGHT) > 0.9,
		"the test head rest really has its bone +Z on the model's side")
	var frame: Dictionary = RECIPE.new().call("_head_gaze_frame", rig, sk)
	check(not frame.is_empty(), "the gaze frame resolves")
	var forward: Vector3 = frame.get("forward", Vector3.INF)
	var up: Vector3 = frame.get("up", Vector3.INF)
	check(forward.distance_to(Vector3.FORWARD) < 0.001,
		"the gaze uses the model face forward, not the head bone's sideways +Z")
	check(up.distance_to(Vector3.UP) < 0.001, "the gaze uses the model up axis")
	check((frame.get("origin", Vector3.INF) as Vector3).is_finite(),
		"the face origin is the head point")
	# The live pose caches a Body handle and leaves PoseRig.mare null. The body face read must
	# still produce the face frame; the old mare-only path fell back to the body forward.
	var hybrid := HYBRID.new()
	hybrid.name = "BodyHybrid"
	hybrid.pivot = Node3D.new()
	hybrid.add_child(hybrid.pivot)
	var body := BODY.new(hybrid, "", null)
	var body_rig := RIG.new()
	body_rig.cache_body(body, sk)
	var body_frame: Dictionary = RECIPE.new().call("_head_gaze_frame", body_rig, sk)
	var body_forward: Vector3 = body_frame.get("forward", Vector3.INF)
	check(body_forward.distance_to(Vector3.FORWARD) < 0.001,
		"a body-cached rig uses the face frame, not the body forward")
	var face_frame := body.face_frame(
		sk.get_bone_global_rest(head).basis.orthonormalized(),
		sk.global_basis.orthonormalized().inverse(),
		sk.global_transform * sk.get_bone_global_pose(head))
	check(face_frame != null, "the body face frame resolves")
	hybrid.free()
	var wrapper := PT.PoseDiagnostics.new(FakeDiagnostics.new())
	var rows := wrapper.debug_gaze_rows()
	check(rows.size() == 1 and rows[0] == "gaze-row",
		"the typed diagnostics wrapper forwards the gaze rows")
	root.remove_child(mare)
	mare.free()
	root.remove_child(sk)
	sk.free()
	if failures == 0:
		print("POSE_GAZE_PASS")
	finish()
