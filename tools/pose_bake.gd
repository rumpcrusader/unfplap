extends SceneTree
## Dev-only bake tool: turns the body rig's rest pose into the shipped `poses/defs/standing_pose.json`
## with the reference recipe, and compares a baked asset with that recipe. The game's own settled
## standing pose is `pony_gait_profile.gd`'s `standing`, bound from the same rest, so rest plus the
## recipe is the act's old procedural stance. A live capture is never the input: at `begin()` the
## gait is still blending and a mid-step frame would be frozen into the base. It never ships:
## `tools/` is outside the pack, and no shipped runtime script preloads it.
##
##   godot --headless --xr-mode off --path . --script res://mods/unfplap/tools/pose_bake.gd \
##     -- --bundled-dir /nonexistent
##   ... -- --bundled-dir /nonexistent --write   # bake and write the shipped asset
##   ... -- --bundled-dir /nonexistent --check   # bake in memory and fail when the checked-in asset is stale
##
## `--bundled-dir /nonexistent` keeps the game's built-in mods out of the headless boot.
##
## The static capture/compare functions are shared by the pose lab and the bake test.

const AUTHORED := preload("res://mods/unfplap/poses/authored_pose.gd")
const RECIPE := preload("res://mods/unfplap/poses/defs/standing.gd")
const RIG := preload("res://mods/unfplap/body/pose_rig.gd")
const BODY := preload("res://world/characters/hybrid_mare/body.glb")

const STANDING_PATH := "res://mods/unfplap/poses/defs/standing_pose.json"
const PONY_BONES := AUTHORED.PONY_BONES


## Records the current pose as an asset. `world_frame` is the live bed or ground frame, and
## `contact_point` is the world support contact (the mattress or the ground). All values are stored
## as the JSON strings the runtime loader reads.
static func capture_pose(skeleton: Skeleton3D, world_frame: Transform3D, contact_point: Vector3,
		config: Dictionary = {}, size_name: String = "canon", body_scale: float = 1.0,
		pose_id: String = "standing", frame_kind: String = "ground") -> Dictionary:
	var data := {
		"id": pose_id,
		"space": AUTHORED.SPACE_LOCAL_REST,
		"frame": frame_kind,
		"rig": {
			"name": AUTHORED.RIG_NAME,
			"bones": AUTHORED.RIG_BONES,
		},
		"reference": {
			"size": size_name,
			"body_scale": body_scale,
			"config": config.duplicate(true),
		},
		"variants": {},
	}
	if skeleton == null:
		return data
	skeleton.force_update_all_bone_transforms()
	var frame_inv := world_frame.affine_inverse()
	var root_bone := AUTHORED.root_bone(skeleton)
	var hips := skeleton.find_bone("pony_hips")
	var hips_frame := frame_inv * (skeleton.global_transform * skeleton.get_bone_global_pose(hips))
	var contact_frame := frame_inv * contact_point
	var anchor := {
		"bone": "pony_hips",
		"transform": var_to_str(hips_frame),
		"contact": var_to_str(hips_frame.affine_inverse() * contact_frame),
		"support": 0.0,
	}
	data["anchor"] = anchor
	data["root"] = var_to_str(frame_inv * (skeleton.global_transform
		* skeleton.get_bone_global_pose(root_bone)))
	data["pony"] = {"bones": delta_bones(skeleton)}
	return data


## The reference recipe applied at `config`, then captured. This is the one bake path: the bake
## tool and the lab's bake button both use it.
static func capture_asset(skeleton: Skeleton3D, world_frame: Transform3D, config: Dictionary,
		size_name: String, contact_point: Vector3, body_scale: float = 1.0,
		pose_id: String = "standing", frame_kind: String = "ground") -> Dictionary:
	if skeleton == null:
		return {}
	var rig: Variant = RIG.new()
	var mare := skeleton.get_parent() as Node3D
	rig.call("cache", mare if mare != null else skeleton, skeleton)
	var recipe: Variant = RECIPE.new()
	recipe.call("apply_reference", rig, skeleton, 1.0, config)
	skeleton.force_update_all_bone_transforms()
	return capture_pose(skeleton, world_frame, contact_point, config, size_name, body_scale,
		pose_id, frame_kind)


## One bone's local-rest delta: `rest.affine_inverse() * pose`. Rotation and position only; the
## runtime resets the pose scale to the rest scale.
static func delta_bones(skeleton: Skeleton3D) -> Dictionary:
	var out := {}
	for name: String in PONY_BONES:
		var bone := skeleton.find_bone(name)
		if bone < 0:
			continue
		var rest := skeleton.get_bone_rest(bone)
		var pose := skeleton.get_bone_pose(bone)
		var delta := rest.affine_inverse() * pose
		out[name] = {
			"rotation": var_to_str(delta.basis.get_rotation_quaternion().normalized()),
			"position": var_to_str(delta.origin),
		}
	return out


## Deterministic, tab-indented JSON. The bake and its `--check` compare this text, so a stale
## shipped asset is detected exactly.
static func serialize(asset: Dictionary) -> String:
	return JSON.stringify(asset, "\t")


## Writes the runtime asset. It refuses a test or fixture path: dev data is never generated into
## the tracked test tree.
static func write_asset(asset: Dictionary, path: String) -> String:
	if path.contains("tests/") or path.contains("fixtures/"):
		return "refusing to write test data at %s" % path
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "cannot write %s" % path
	file.store_string(serialize(asset))
	file.close()
	return ""


## Applies an asset and the reference recipe to the same rig and reports the worst bone error.
## `skeleton` should be at rest; the function resets it between the two passes.
static func compare(asset: Dictionary, skeleton: Skeleton3D, world_frame: Transform3D,
		config: Dictionary, size_name: String, body_scale: float = 1.0) -> Dictionary:
	var loader: Variant = AUTHORED.new()
	var parsed: Variant = JSON.parse_string(serialize(asset))
	var load_error := str(loader.call("load_data", parsed as Dictionary))
	if not load_error.is_empty():
		return {"ok": false, "error": load_error, "worst_deg": INF, "worst_m": INF}
	var rig: Variant = RIG.new()
	var mare := skeleton.get_parent() as Node3D
	rig.call("cache", mare if mare != null else skeleton, skeleton)
	# The reference is the recipe applied to the rig as given (the fixture's settled stance for the
	# bake, a rest rig in the synthetic test); capture_asset used the same pose.
	skeleton.force_update_all_bone_transforms()
	var recipe: Variant = RECIPE.new()
	recipe.call("apply_reference", rig, skeleton, 1.0, config)
	skeleton.force_update_all_bone_transforms()
	var reference := _local_poses(skeleton)
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	loader.call("apply_pony", skeleton, 1.0, world_frame, body_scale, size_name)
	skeleton.force_update_all_bone_transforms()
	var applied := _local_poses(skeleton)
	var worst_deg := 0.0
	var worst_m := 0.0
	var worst_name := ""
	for name: String in reference:
		if not applied.has(name):
			return {"ok": false, "error": "missing %s" % name, "worst_deg": INF,
				"worst_m": INF}
		var a: Transform3D = reference[name]
		var b: Transform3D = applied[name]
		var qa := a.basis.orthonormalized().get_rotation_quaternion().normalized()
		var qb := b.basis.orthonormalized().get_rotation_quaternion().normalized()
		var angle := rad_to_deg(qa.angle_to(qb))
		var distance := a.origin.distance_to(b.origin)
		if angle > worst_deg:
			worst_deg = angle
			worst_name = name
		worst_m = maxf(worst_m, distance)
	var ok := worst_deg <= 0.1 and worst_m <= 0.001
	return {
		"ok": ok, "error": "", "worst_deg": worst_deg, "worst_m": worst_m,
		"worst_name": worst_name, "bones": reference.size(),
	}


static func _local_poses(skeleton: Skeleton3D) -> Dictionary:
	var out := {}
	for name: String in PONY_BONES:
		var bone := skeleton.find_bone(name)
		if bone >= 0:
			out[name] = skeleton.get_bone_pose(bone)
	return out


## The lowest point of the body mesh AABB in world space. The skinned mesh AABB ignores bone poses,
## so this is the documented approximation for the support contact.
static func body_contact(pony: Node3D) -> Vector3:
	var box := AABB()
	var first := true
	for node: Node in pony.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var world: AABB = mesh.global_transform * mesh.mesh.get_aabb()
		box = world if first else box.merge(world)
		first = false
	if first:
		return Vector3.INF
	return box.position


# ---------------------------------------------------------------------------------------------
# The command-line tool


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var mode := _mode()
	var pony := BODY.instantiate() as Node3D
	root.add_child(pony)
	await process_frame
	var skeleton := _skeleton(pony)
	if skeleton == null:
		print("[pose_bake] FAIL no body skeleton")
		quit(1)
		return
	# The bake input is the rig's rest pose. It is the game's own settled standing pose
	# (`pony_gait_profile.gd`: `standing = rest.duplicate()`, returned at zero gait blend), so
	# this is the stance the act's procedural recipe used to be applied to.
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	var frame := Transform3D.IDENTITY
	var config: Dictionary = RECIPE.reference_config()
	var size_name := "canon"
	var body_scale := 1.0
	var contact := body_contact(pony)
	var asset := capture_asset(skeleton, frame, config, size_name, contact, body_scale,
		"standing", "ground")
	if mode != "check":
		var write_error := write_asset(asset, STANDING_PATH)
		if not write_error.is_empty():
			print("[pose_bake] FAIL %s" % write_error)
			quit(1)
			return
		print("[pose_bake] wrote %s bones=%d" % [
			STANDING_PATH,
			((asset.get("pony") as Dictionary).get("bones") as Dictionary).size()])
	if mode != "write":
		var check_error := ""
		if not FileAccess.file_exists(STANDING_PATH):
			check_error = "no shipped asset at %s" % STANDING_PATH
		else:
			var shipped := FileAccess.get_file_as_string(STANDING_PATH)
			if shipped != serialize(asset):
				check_error = "the shipped asset is stale; run --write"
		if check_error.is_empty():
			# `capture_asset` left the recipe on the rig; compare needs the reference pose again.
			skeleton.reset_bone_poses()
			skeleton.force_update_all_bone_transforms()
			var result := compare(asset, skeleton, frame, config, size_name, body_scale)
			if not bool(result.get("ok", false)):
				check_error = "compare failed: %s" % str(result)
			else:
				print("[pose_bake] compare bones=%d worst=%.5f m / %.4f deg" % [
					int(result.get("bones", 0)), float(result.get("worst_m", 0.0)),
					float(result.get("worst_deg", 0.0))])
		if not check_error.is_empty():
			print("[pose_bake] FAIL %s" % check_error)
			quit(1)
			return
	print("[pose_bake] PASS")
	quit(0)


func _mode() -> String:
	var mode := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--write":
			mode = "write"
		elif arg == "--check":
			mode = "check"
	return mode


func _skeleton(node: Node) -> Skeleton3D:
	for child: Node in node.find_children("*", "Skeleton3D", true, false):
		return child as Skeleton3D
	return null
