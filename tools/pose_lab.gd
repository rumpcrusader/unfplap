@tool
extends Node3D
## The pose lab. Dev tool only; it never ships.
##
## The **scene** is the authoring source: `Pony`, `Bed` and one Anon rig are saved in it and you
## pose the skeletons with the editor's Skeleton3D bone gizmo. **Save pose** exports the pose as a
## authored document under `poses/defs/<id>_pose.json`, and that JSON is the only thing the game
## reads. Never edit the JSON by hand; export it again instead.
##
## `Frame kind` selects a bed pose or a ground pose. Ground mode adds a floor and a `Contact`
## marker, hides the bed and the shot cameras and derives the frame from the pony root. `Anon mode`
## selects whether an Anon rig is exported with the pose (`act_body`), skipped (`player_body`) or
## ignored (`none`).
##
## A scene that has no rigs yet builds a fresh set once (pony, stand-in bed or floor, camera and
## `Anon3`) and seeds it from the JSON, so the lab also works from an empty scene.
##
## **Reset pony** and **Reset Anon** restore that rig to the last loaded or saved pose; **Reset all**
## also restores the Contact marker and shot cameras. **Reset bones** rests every skeleton without
## moving a rig.
##
## The JSON is the source of truth for the runtime. The runtime never reads this script.

const PONY_MESH := preload("res://world/characters/hybrid_mare/body.glb")
const ANON_RIG := preload("res://player/anon_body.tscn")
## The game's own sitting posture clips. The Sit pony button samples the settled `sit` pose, so the
## lab starts from exactly the pose the game's posture system holds.
const POSTURES := preload("res://world/characters/hybrid_mare/pony_postures.res")
const AUTHORED := preload("res://mods/unfplap/poses/authored_pose.gd")
const BAKE := preload("res://mods/unfplap/tools/pose_bake.gd")
const RECIPE := preload("res://mods/unfplap/poses/defs/standing.gd")

const DEFAULT_POSE_ID := "missionary"
## The authored camera transforms of the act's shot, node name -> shot key: the neutral start (lean
## 0), the pulled-back S end, the forward W end (the kiss), and the two side leans. Their positions
## and directions are exported; the bed's look path blends both, and the placement takes the start's
## direction as the rig's base aim.
const SHOT_NODES := [
	["ShotStart", "start"],
	["ShotBack", "back"],
	["ShotFront", "front"],
	["ShotLeft", "left"],
	["ShotRight", "right"],
]
## The rig exported under the JSON's `anon` key.
const ANON_EXPORT_NAME := "Anon3"

@export var pose_id := DEFAULT_POSE_ID
## The authored pose's frame. Missionary is bed; a standing pose is ground.
@export_enum("bed", "ground") var frame_kind := "bed"
## `act_body` exports the saved Anon rig with the pose; `player_body` and `none` skip it.
@export_enum("act_body", "player_body", "none") var anon_mode := "act_body"
## Empty derives `poses/defs/<pose_id>_pose.json`. The exporter sets it to a scratch path for `--out`.
@export var pose_path_override := ""
@export var mattress_top := 0.65
@export var bed_size := Vector3(1.6, 0.55, 2.2)
@export var show_colliders := false
@export var show_skeleton := false
## Dev preview only, never exported. The runtime scales the rig's body by her own scale and the
## authored pose by the same factor about the mattress centre, so this preview does the same to the
## pony, the Anons and the shot cameras. **Save pose** refuses while it is not 1, so the JSON stays
## canon. Set it to 1.35 or 1.7 to inspect a JRHNBR or Same Height body.
@export var preview_size := 1.0:
	set(value):
		preview_size = clampf(value, 0.1, 4.0)
		if _built:
			_apply_preview()

@export_tool_button("Save pose") var save_pose: Callable = _save_pose
@export_tool_button("Load pose") var load_pose: Callable = _load_pose
@export_tool_button("Bake standing") var bake_standing: Callable = _bake_standing
@export_tool_button("Compare baked vs recipe") var compare_bake: Callable = _compare_baked
@export_tool_button("Reset bones") var reset: Callable = _reset_bones
@export_tool_button("Reset pony") var reset_pony: Callable = _reset_pony
@export_tool_button("Reset Anon") var reset_anon: Callable = _reset_anon
@export_tool_button("Reset all") var reset_all: Callable = _reset_all
@export_tool_button("Capture") var capture: Callable = _capture
@export_tool_button("Show colliders") var toggle_colliders: Callable = _toggle_colliders
@export_tool_button("Show skeleton") var toggle_skeleton: Callable = _toggle_skeleton
@export_tool_button("Select pony skeleton") var select_skeleton: Callable = _select_skeleton
@export_tool_button("Select Anon3 skeleton") var select_anon3_skeleton: Callable = _select_anon3_skeleton
@export_tool_button("Pose help") var pose_help: Callable = _print_pose_help
@export_tool_button("Fit pony to bed") var fit_button: Callable = _fit_pony_to_bed
@export_tool_button("Sit pony") var sit_button: Callable = _sit_pony
@export_tool_button("Mirror Anon targets") var mirror_button: Callable = _mirror_anon_targets
@export_tool_button("Add shot cameras") var shot_cameras_button: Callable = _add_shot_cameras
@export_tool_button("Aim shots from Anon's eye") var aim_shots_button: Callable = _aim_shots_from_anon

var _pony: Node3D
var _pony_skel: Skeleton3D
var _anons: Array[Node3D] = []
var _anon_skels: Array[Skeleton3D] = []
var _bed: Node3D
var _built := false
## The rig transforms the preview scaled from, so returning to 1.0 restores them exactly.
var _preview_originals: Dictionary = {}
## True when the lab created the Contact marker itself, so a pose load may move it.
var _contact_generated := false
## The last loaded or saved arrangement. The reset buttons restore these bone poses and transforms,
## and the reset all also restores the Contact marker and the shot cameras. The reference is captured
## before the preview is applied, so it is always the authored arrangement.
var _reference_pony := Transform3D.IDENTITY
var _reference_pony_valid := false
var _reference_anon: Dictionary = {}
var _reference_shots: Dictionary = {}
var _reference_contact: Variant = null
var _reference_pony_bones: Array[Transform3D] = []
var _reference_anon_bones: Dictionary = {}


func _ready() -> void:
	if not Engine.is_editor_hint():
		return
	_adopt_or_build()
	# The scene is the fallback reference when no pose document loads. A successful load or save
	# replaces it with the authored arrangement.
	_capture_reference()
	# The JSON is the source of truth: the scene keeps only the rig roots and the shot cameras,
	# because Godot discards instance-child overrides when it saves the scene. Opening it therefore
	# always applies the exported pose and shot positions. **Save pose** is what writes them back.
	_load_pose()
	_apply_preview()
	call_deferred("_editor_ready")


## Opens the bottom Skeleton panel and prints the pose steps. Godot 4.5 has no
## "Pose" button: posing means selecting a bone and rotating it in the viewport.
## It does not steal the selection, because that would hide the tool buttons in
## the Inspector; "Select pony skeleton" is the explicit way to jump there.
func _editor_ready() -> void:
	if not Engine.is_editor_hint():
		return
	_print_pose_help()


func _print_pose_help() -> void:
	print("[poselab] POSING: Godot 4.5 has no 'Pose' button.")
	print("[poselab]   1. Select a bone in the bottom Skeleton panel's bone list.")
	print("[poselab]   2. Leave the Skeleton panel's 'Edit' toggle OFF (that edits rest bones).")
	print("[poselab]   3. In the 3D viewport press R and drag a gizmo ring to rotate the bone.")
	print("[poselab]   4. Save the scene, then click 'Save pose' to export the JSON.")
	print("[poselab] ANON: pose his bones the same way; 'Select Anon3 skeleton' jumps there.")
	print("[poselab]       Only body bones are exported for the pony; the game owns the head,")
	print("[poselab]       ears, lids, wings, mane and tail.")
	print("[poselab] 'Fit pony to bed' drops her onto the mattress after you move her.")
	print("[poselab] 'Sit pony' applies the game's own settled sit clip to her skeleton.")
	print("[poselab] 'Aim shots from Anon's eye' re-aims the five shot cameras at her body from his eye.")
	print("[poselab] ShotStart is pinned to Anon's authored eye on load and save; drag it only to inspect.")
	print("[poselab] 'Reset pony' / 'Reset Anon' restore that rig to the last loaded or saved pose.")
	print("[poselab] 'Reset all' also restores the Contact marker and shot cameras.")
	print("[poselab] 'Reset bones' rests every skeleton and leaves the rigs where they are.")


## Adopts the rigs saved in the scene. The scene is the authoring source, so opening it must never
## strip or rebuild anything. Returns true when a fresh set had to be built.
func _adopt_or_build() -> bool:
	if _built:
		return false
	_pony = get_node_or_null("Pony") as Node3D
	if _pony == null:
		_pony = _find_rig_by_prefix("Pony")
	_make_editable(_pony)
	_bed = get_node_or_null("Bed") as Node3D
	_pony_skel = _find_skel(_pony) if _pony != null else null
	_anons.clear()
	_anon_skels.clear()
	for child in get_children():
		if not child.name.begins_with("Anon"):
			continue
		var rig := child as Node3D
		if rig == null or rig.name == "AnonBody":
			continue
		_make_editable(rig)
		_hold_anon(rig)
	# A saved or nested rig can carry a Godot numeric suffix (Pony2, Anon32) after a duplicate was
	# made once. Adopt that rig instead of building another fresh set beside it.
	if _anons.is_empty():
		for rig in _find_rigs_by_prefix("Anon"):
			_make_editable(rig)
			_hold_anon(rig)
	_built = true
	if _pony != null and _bed != null:
		_prepare_frame_nodes()
		print("[poselab] adopted scene rigs: pony=%s anons=%d" % [
			str(_pony_skel), _anons.size()])
		return false
	_build_fresh()
	return true


## Builds the rigs a blank scene is missing. Only used when the scene carries none.
func _build_fresh() -> void:
	if _pony == null:
		_pony = _find_rig_by_prefix("Pony")
		if _pony != null:
			_make_editable(_pony)
			_pony_skel = _find_skel(_pony)
	if _pony == null:
		_pony = PONY_MESH.instantiate()
		_pony.name = "Pony"
		add_child(_pony)
		_own(_pony)
		_pony_skel = _find_skel(_pony)
	if _anons.is_empty():
		for rig in _find_rigs_by_prefix("Anon"):
			_make_editable(rig)
			_hold_anon(rig)
	if _anons.is_empty():
		var rig: Node3D = ANON_RIG.instantiate()
		rig.name = ANON_EXPORT_NAME
		add_child(rig)
		_own(rig)
		_hold_anon(rig)
	if _bed == null and frame_kind == "bed":
		_bed = _make_bed()
		add_child(_bed)
		_own(_bed)
	_prepare_frame_nodes()
	print("[poselab] built fresh pony=%s bones=%d anons=%d frame=%s" % [
		str(_pony_skel), _pony_skel.get_bone_count() if _pony_skel != null else -1,
		_anons.size(), frame_kind])


## The Contact marker the authored support point is read from and written back to. The lab creates
## it on first use; a scene that already carries one keeps it.
func _ensure_contact_marker() -> Node3D:
	var marker := get_node_or_null("Contact") as Node3D
	if marker != null:
		return marker
	marker = Marker3D.new()
	marker.name = "Contact"
	add_child(marker)
	_own(marker)
	_contact_generated = true
	return marker


## Shows the nodes the selected frame uses: the bed and the shot cameras in bed mode, the floor and
## the contact marker in ground mode.
func _prepare_frame_nodes() -> void:
	if _bed != null:
		_bed.visible = frame_kind == "bed"
	for entry: Array in SHOT_NODES:
		var node := get_node_or_null(str(entry[0])) as Node3D
		if node != null:
			node.visible = frame_kind == "bed"
	if frame_kind == "ground" and get_node_or_null("Floor") == null:
		var floor_body := StaticBody3D.new()
		floor_body.name = "Floor"
		var mesh := MeshInstance3D.new()
		mesh.name = "FloorMesh"
		var box := BoxMesh.new()
		box.size = Vector3(8.0, 0.05, 8.0)
		mesh.mesh = box
		mesh.position = Vector3(0.0, -0.025, 0.0)
		floor_body.add_child(mesh)
		add_child(floor_body)
		_own(floor_body)
	if get_node_or_null("Contact") == null:
		var contact := _ensure_contact_marker()
		contact.global_position = _computed_contact()
	elif _contact_generated:
		var marker := get_node_or_null("Contact") as Node3D
		marker.global_position = _computed_contact()


## Registers one Anon rig. Its own controller rewrites the IK targets every frame, which would
## overwrite everything posed here; stop its process but keep the script so its `_ready` setup
## (mesh visibility) still runs.
func _hold_anon(rig: Node3D) -> void:
	rig.set_process(false)
	rig.set_physics_process(false)
	_anons.append(rig)
	_anon_skels.append(_find_skel(rig))


## Shifts the pony so her lowest mesh point sits on the mattress top. The skinned
## mesh AABB ignores bone poses, so this is an approximation for the body only.
func _fit_pony_to_bed() -> void:
	if _pony == null:
		return
	var box := _pony_world_aabb()
	if not box.has_volume():
		print("[poselab] no pony mesh bounds")
		return
	var at := _global_of(_pony)
	at.origin.y += _mattress_y() - box.position.y
	_set_global(_pony, at)
	print("[poselab] pony fitted to y=%.3f" % at.origin.y)


## Apply the game's own settled sitting posture to the pony skeleton. The source is the same
## `pony_postures.res` library the game's posture part plays; the last key of `sit` is the held
## sitting pose. This writes bones only, so the Pony node and the bed frame stay where they are.
func _sit_pony() -> void:
	if _pony_skel == null:
		print("[poselab] no pony skeleton to sit")
		return
	var clip: Animation = POSTURES.get_animation("sit")
	if clip == null:
		print("[poselab] no 'sit' clip in the game's posture library")
		return
	if _pony != null:
		_stop_animation_players(_pony)
	_apply_animation_pose(_pony_skel, clip, clip.length)
	print("[poselab] pony sat from the game's pony_postures sit clip")


## One animation's settled bone pose on a skeleton, addressed by the clip's bone subnames.
func _apply_animation_pose(sk: Skeleton3D, clip: Animation, time: float) -> void:
	sk.reset_bone_poses()
	for track in clip.get_track_count():
		var bone := sk.find_bone(String(clip.track_get_path(track).get_concatenated_subnames()))
		if bone < 0:
			continue
		match clip.track_get_type(track):
			Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(bone, clip.rotation_track_interpolate(track, time))
			Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(bone, clip.position_track_interpolate(track, time))
			Animation.TYPE_SCALE_3D:
				sk.set_bone_pose_scale(bone, clip.scale_track_interpolate(track, time))
	sk.force_update_all_bone_transforms()


## Mirrors the left hand and foot targets onto the right ones across each rig's
## centre plane (local X = 0). The rig's body centre is its origin, so the
## mirror is a pure lateral reflection: x -> -x, y and z stay. The user poses the
## left side and the right follows; the rig itself never moves.
func _mirror_anon_targets() -> void:
	if _anons.is_empty():
		print("[poselab] no Anons to mirror")
		return
	for rig in _anons:
		if rig == null:
			continue
		for pair in [["LeftHandTarget", "RightHandTarget"], ["LeftFootTarget", "RightFootTarget"]]:
			var left := rig.find_child(pair[0], true, false) as Node3D
			var right := rig.find_child(pair[1], true, false) as Node3D
			if left == null or right == null:
				continue
			var mirrored: Vector3 = left.position
			mirrored.x = -mirrored.x
			right.position = mirrored
	print("[poselab] mirrored Anon targets (left -> right) across local X=0")


func _pony_world_aabb() -> AABB:
	var box := AABB()
	var first := true
	for node in _pony.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var local: AABB = mesh.mesh.get_aabb()
		var world: AABB = mesh.global_transform * local
		box = world if first else box.merge(world)
		first = false
	return box


## In the editor the instantiated nodes only appear in the Scene dock and can be
## selected with the gizmo when they carry the edited scene's owner. The glb is
## body → RainbowDashRig_001 → Skeleton3D, so this has to walk the whole tree or
## the Skeleton3D stays hidden inside the sub-scene. The sub-scene also needs
## "editable children" on or the editor keeps its internals collapsed.
## The saved rigs are instances of the game scenes, so their skeleton sits inside the sub-scene.
## The editor only shows it in the Scene dock (and only hands it the bone gizmo) when the instance
## has "editable children"; that flag is editor scene state, not pose data, so it is applied every
## time the scene opens. Applying it here preserves young parenting: the internals stay owned by
## the sub-scene, so saving this scene never writes them out.
func _make_editable(node: Node) -> void:
	if not Engine.is_editor_hint() or node == null:
		return
	# `set_editable_instance` is called on the parent with the instance as its argument; the flag
	# lives on the instance node. Every instance root in the subtree needs it (the glb rig root and
	# anything nested below it), or the editor keeps that part collapsed.
	var parent := node.get_parent()
	if not node.scene_file_path.is_empty() and parent != null:
		parent.set_editable_instance(node, true)
	for child in node.get_children():
		_make_editable(child)


func _own(node: Node) -> void:
	if not Engine.is_editor_hint():
		return
	var root := get_tree().edited_scene_root
	if root == null or root == node:
		return
	node.owner = root
	if not node.scene_file_path.is_empty() and node.get_parent() != null:
		node.get_parent().set_editable_instance(node, true)
	for child in node.get_children():
		_own(child)


## The first rig under a name prefix that has a skeleton, preferring the exact name. A Godot
## numeric suffix (Pony2) is still the same authored rig; adopting it prevents a second fresh rig.
func _find_rig_by_prefix(prefix: String) -> Node3D:
	var exact := get_node_or_null(prefix) as Node3D
	if exact != null and _find_skel(exact) != null:
		return exact
	var best: Node3D = null
	for node in find_children(prefix + "*", "Node3D", true, false):
		var rig := node as Node3D
		if rig == null or rig.name == "AnonBody" or _find_skel(rig) == null:
			continue
		if best == null or String(rig.name).length() < String(best.name).length():
			best = rig
	return best


## Every rig under a name prefix that has a skeleton, skipping nested body children and a rig
## already covered by an ancestor in the list.
func _find_rigs_by_prefix(prefix: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for node in find_children(prefix + "*", "Node3D", true, false):
		var rig := node as Node3D
		if rig == null or rig.name == "AnonBody" or _find_skel(rig) == null:
			continue
		var nested := false
		for existing in out:
			if existing.is_ancestor_of(rig):
				nested = true
				break
		if nested:
			continue
		out.append(rig)
	return out


func _find_skel(node: Node) -> Skeleton3D:
	for child in node.find_children("*", "Skeleton3D", true, false):
		return child as Skeleton3D
	return null


func _make_bed() -> Node3D:
	var bed := StaticBody3D.new()
	bed.name = "Bed"
	var mesh := MeshInstance3D.new()
	mesh.name = "BedMesh"
	var box := BoxMesh.new()
	box.size = bed_size
	mesh.mesh = box
	bed.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.name = "BedShape"
	var box_shape := BoxShape3D.new()
	box_shape.size = bed_size
	shape.shape = box_shape
	bed.add_child(shape)
	bed.position = Vector3(0.0, mattress_top - bed_size.y * 0.5, 0.0)
	return bed


## World transform without the scene tree. `Node3D.global_transform` returns identity (and logs
## an error) outside the tree, and the headless export deliberately instantiates the scene
## without adding it, so the parent chain is composed here instead.
func _global_of(node: Node3D) -> Transform3D:
	var chain: Array[Node3D] = []
	var current: Node = node
	while current is Node3D:
		chain.push_front(current as Node3D)
		current = current.get_parent()
	var out := Transform3D.IDENTITY
	for item in chain:
		out *= item.transform
	return out


## The same for writing, in the node's own parent space.
func _set_global(node: Node3D, value: Transform3D) -> void:
	var parent := node.get_parent() as Node3D
	node.transform = value if parent == null else _global_of(parent).affine_inverse() * value


## The stand-in bed's box, from the mesh so an adopted scene bed keeps its own.
func _bed_world_size() -> Vector3:
	if _bed != null:
		var mesh := _bed.get_node_or_null("BedMesh") as MeshInstance3D
		if mesh != null and mesh.mesh is BoxMesh:
			return (mesh.mesh as BoxMesh).size
	return bed_size


## World height of the stand-in bed's top surface.
func _mattress_y() -> float:
	if _bed == null:
		return mattress_top
	var size := _bed_world_size()
	if size == Vector3.ZERO:
		return mattress_top
	return (_global_of(_bed) * Vector3(0.0, size.y * 0.5, 0.0)).y


## The pose space every exported transform is written in. Bed mode: origin at the middle of the
## mattress top, axes the bed's own, `+Z` her head direction. Ground mode: the pony root's own
## orthonormal basis and position, with the floor as the support.
func _pose_frame() -> Transform3D:
	return _ground_frame() if frame_kind == "ground" else _bed_frame()


## The live frame kind. Missionary is a bed pose by definition; the standing family is ground.
func _frame_kind() -> String:
	return "ground" if pose_id != "missionary" and frame_kind == "ground" else "bed"


func _bed_frame() -> Transform3D:
	if _bed == null:
		return Transform3D(Basis.IDENTITY, Vector3(0.0, mattress_top, 0.0))
	var bed_xform := _global_of(_bed)
	var at := bed_xform.origin
	return Transform3D(bed_xform.basis.orthonormalized(), Vector3(at.x, _mattress_y(), at.z))


func _ground_frame() -> Transform3D:
	if _pony == null:
		return Transform3D.IDENTITY
	var at := _global_of(_pony)
	return Transform3D(at.basis.orthonormalized(), at.origin)


## The support contact in world space: the `Contact` marker when the scene has one, else the pose
## space's computed contact.
func _contact_point() -> Vector3:
	var marker := get_node_or_null("Contact") as Node3D
	if marker != null:
		return _global_of(marker).origin
	return _computed_contact()


## The contact the frame implies without a marker: a bed pose uses the mattress point directly
## below the hips (her back on the mattress); a ground pose uses the lowest body mesh AABB point.
func _computed_contact() -> Vector3:
	if _pony == null:
		return Vector3.ZERO
	if _frame_kind() == "bed":
		var frame := _bed_frame()
		var hips := _pony_skel.find_bone("pony_hips") if _pony_skel != null else -1
		if hips >= 0:
			_pony_skel.force_update_all_bone_transforms()
			var hips_world: Vector3 = _pony_skel.global_transform \
				* _pony_skel.get_bone_global_pose(hips).origin
			return Vector3(hips_world.x, frame.origin.y, hips_world.z)
		return frame.origin
	return BAKE.body_contact(_pony)


## The derived `poses/defs/<id>_pose.json` path, or the exporter's scratch override.
func pose_path() -> String:
	if not pose_path_override.is_empty():
		return pose_path_override
	return "res://mods/unfplap/poses/defs/%s_pose.json" % pose_id


## Dev preview: move the pony, the Anons and the shot cameras by the anchor/contact rule — their
## origins scale about the hips anchor and ride the contact lift; the authored basis is untouched.
## The originals are captured once, so returning to 1.0 restores the authored scene exactly.
## **Save pose** refuses while a preview is active.
func _apply_preview() -> void:
	if _pony == null or (_bed == null and frame_kind == "bed"):
		return
	if _preview_originals.is_empty():
		_preview_originals["pony"] = _pony.transform
		_preview_originals["anons"] = {}
		for rig in _anons:
			_preview_originals["anons"][rig] = rig.transform
		_preview_originals["shots"] = {}
		for entry: Array in SHOT_NODES:
			var node := get_node_or_null(str(entry[0])) as Node3D
			if node != null:
				_preview_originals["shots"][node] = node.transform
	var frame := _pose_frame()
	var s := preview_size
	var here := frame.origin
	var lift := 0.0
	var anchor_origin := here
	if _pony_skel != null:
		var hips := _pony_skel.find_bone("pony_hips")
		if hips >= 0:
			_pony_skel.force_update_all_bone_transforms()
			var hips_world: Transform3D = _pony_skel.global_transform \
				* _pony_skel.get_bone_global_pose(hips)
			anchor_origin = hips_world.origin
			var contact_world := _contact_point()
			var contact_scaled := anchor_origin + (contact_world - anchor_origin) * s
			lift = here.y - contact_scaled.y
	for key in _preview_originals["shots"]:
		var node: Node3D = key
		var original: Transform3D = _preview_originals["shots"][node]
		_set_global(node, Transform3D(original.basis,
			anchor_origin + (original.origin - anchor_origin) * s + Vector3.UP * lift))
	_set_global(_pony, Transform3D((_preview_originals["pony"] as Transform3D).basis,
		anchor_origin + ((_preview_originals["pony"] as Transform3D).origin - anchor_origin) * s
		+ Vector3.UP * lift))
	for rig in _anons:
		var original: Transform3D = _preview_originals["anons"][rig]
		_set_global(rig, Transform3D(original.basis,
			anchor_origin + (original.origin - anchor_origin) * s + Vector3.UP * lift))


## Creates any missing shot cameras at a first guess worked out from the pose: start over her
## chest, back over her pelvis, front at her face for the kiss, and the two side leans beside the
## start. Drag them where you want and save the scene.
func _add_shot_cameras() -> void:
	if _pony_skel == null:
		print("[poselab] no pony skeleton to place the shots from")
		return
	var neck := _bone_world(_pony_skel, "pony_neck1", "pony_neck2")
	var hips := _bone_world(_pony_skel, "pony_hips")
	var head := _bone_world(_pony_skel, "pony_head")
	if not neck.is_finite() or not hips.is_finite() or not head.is_finite():
		print("[poselab] cannot read the neck, hips and head")
		return
	# Her rump is the opposite way from the head: in the lab's bed space that is -Z.
	var rump := Vector3(0.0, 0.0, -1.0)
	var start := neck + Vector3.UP * 0.35 + rump * 0.75
	var eye := _anon_eye()
	if eye.is_finite():
		start = eye
	var guesses := {
		"start": [start, neck],
		"back": [hips + Vector3.UP * 0.35 + rump * 0.35, hips + Vector3.UP * 0.10],
		"front": [head + rump * 0.40 + Vector3.UP * 0.20, head],
		"left": [start + Vector3.LEFT * 0.35, neck],
		"right": [start + Vector3.RIGHT * 0.35, neck],
	}
	var added: Array[String] = []
	for entry: Array in SHOT_NODES:
		var node_name := str(entry[0])
		if get_node_or_null(node_name) != null:
			continue
		var guess: Array = guesses[str(entry[1])]
		_make_shot(node_name, guess[0], guess[1])
		added.append(node_name)
	if added.is_empty():
		print("[poselab] all shot cameras already exist")
	else:
		print("[poselab] added %s; drag them and save the scene" % ", ".join(added))


func _make_shot(name: String, at: Vector3, look_at: Vector3) -> Node3D:
	var shot := Camera3D.new()
	shot.name = name
	shot.fov = 75.0
	add_child(shot)
	_own(shot)
	var basis := Basis.looking_at((look_at - at).normalized(), Vector3.UP)
	_set_global(shot, Transform3D(basis, at))
	return shot


## World origin between two bones (or of the first one when the second is missing).
func _bone_world(sk: Skeleton3D, first: String, second := "") -> Vector3:
	var a := sk.find_bone(first)
	if a < 0:
		return Vector3.INF
	var at := sk.global_transform * sk.get_bone_global_pose(a).origin
	if second.is_empty():
		return at
	var b := sk.find_bone(second)
	if b < 0:
		return at
	return (at + sk.global_transform * sk.get_bone_global_pose(b).origin) * 0.5


## The exported Anon's live eye in the lab, read through the same exports the act body uses: his
## posed head plus the game body's own desktop eye offset. The runtime camera sits here for an
## act_body bed pose, so shots authored from another point aim past her.
func _anon_eye() -> Vector3:
	var rig := _export_anon()
	if rig == null:
		return Vector3.INF
	var index := _anons.find(rig)
	if index < 0 or index >= _anon_skels.size():
		return Vector3.INF
	var sk := _anon_skels[index]
	if sk == null:
		return Vector3.INF
	var head := sk.find_bone("Head")
	if head < 0:
		return Vector3.INF
	var head_offset := Vector3(0.0, -0.089, 0.083)
	var offset: Variant = rig.get("head_offset")
	if offset is Vector3:
		head_offset = offset
	var forward: Variant = rig.get("desktop_body_forward")
	if forward is float or forward is int:
		head_offset.z -= float(forward)
	var scale_value: Variant = rig.get("model_scale")
	var model_scale := float(scale_value) if scale_value is float or scale_value is int else 1.0
	var rest := sk.get_bone_global_rest(head).basis.orthonormalized()
	var facing := rest.inverse() * Basis(Vector3.UP, PI)
	var eye_rel := Transform3D(facing, -(facing * head_offset * model_scale))
	var eye := sk.global_transform * sk.get_bone_global_pose(head) * eye_rel
	return eye.origin if eye.origin.is_finite() else Vector3.INF


## Keep ShotStart's origin at Anon's authored eye in the bed frame. Every act-body bed pose puts
## the live camera at that eye, so a hand-moved or stale start would shift the authored look path
## away from the in-game camera position. The authored aim basis is kept.
func _pin_start_shot() -> void:
	if _frame_kind() != "bed" or anon_mode != "act_body":
		return
	var eye := _anon_eye()
	if not eye.is_finite():
		return
	var node := get_node_or_null("ShotStart") as Node3D
	if node == null:
		return
	var current := _global_of(node)
	if current.origin.distance_to(eye) > 0.00001:
		_set_global(node, Transform3D(current.basis, eye))


## One click for a pose borrowed from another: the runtime puts the camera at his eye and only the
## shot bases aim it, so a look path saved from the old pose keeps pointing at the mattress. Re-aim
## all five from the eye at her neck, face, hips and legs; the user then saves the pose.
func _aim_shots_from_anon() -> void:
	if _frame_kind() != "bed" or _pony_skel == null:
		print("[poselab] 'Aim shots from Anon's eye' needs a bed pose with a pony and an Anon rig")
		return
	var eye := _anon_eye()
	if not eye.is_finite():
		print("[poselab] no Anon eye: adopt an Anon rig with a Head bone")
		return
	var targets := {
		"start": _bone_world(_pony_skel, "pony_neck1", "pony_neck2"),
		"front": _bone_world(_pony_skel, "pony_head"),
		"back": _bone_world(_pony_skel, "pony_hips"),
		"left": _bone_world(_pony_skel, "pony_hoof_L"),
		"right": _bone_world(_pony_skel, "pony_hoof_R"),
	}
	var placed := 0
	for entry: Array in SHOT_NODES:
		var key := str(entry[1])
		var target: Vector3 = targets.get(key, Vector3.INF)
		if not target.is_finite():
			print("[poselab] no %s target bone; shot left alone" % key)
			continue
		var direction := target - eye
		if direction.length_squared() < 0.000001:
			continue
		var node := _ensure_shot_node(str(entry[0]))
		_set_global(node, Transform3D(Basis.looking_at(direction.normalized(), Vector3.UP), eye))
		placed += 1
	print("[poselab] aimed %d shots from Anon's eye; click 'Save pose' to write them" % placed)


## At save time, name the borrowed-look-path trap instead of writing a camera that starts at his
## eye and aims at the mattress. ShotStart's origin is pinned separately; this warns on a stale aim.
func _warn_stale_start_shot() -> void:
	if _frame_kind() != "bed" or anon_mode != "act_body" or _pony_skel == null:
		return
	var start := get_node_or_null("ShotStart") as Node3D
	var eye := _anon_eye()
	var target := _bone_world(_pony_skel, "pony_neck1", "pony_neck2")
	if start == null or not eye.is_finite() or not target.is_finite():
		return
	var to_her := target - eye
	if to_her.length_squared() < 0.000001:
		return
	var aim := -start.global_transform.basis.z
	if rad_to_deg(aim.angle_to(to_her.normalized())) > 60.0:
		print("[poselab] warning: ShotStart aims away from the pony; the live camera starts at Anon's eye. Click 'Aim shots from Anon's eye' before saving.")


func _save_pose() -> void:
	if _pony == null or _pony_skel == null:
		push_error("PoseLab: nothing to save")
		return
	if preview_size != 1.0:
		print("[poselab] refusing to save while the preview is %.2f; set Preview size to 1" % preview_size)
		return
	_pin_start_shot()
	var frame := _pose_frame()
	var data := BAKE.capture_pose(_pony_skel, frame, _contact_point(), {}, "canon", 1.0,
		pose_id, _frame_kind())
	_attach_scene_blocks(data, frame)
	if (data["pony"]["bones"] as Dictionary).is_empty():
		push_error("PoseLab: the rig is at rest; load the pose before saving it")
		print("[poselab] refusing to save an empty pose (the scene rig is at its rest pose)")
		return
	_warn_stale_start_shot()
	var write_error := BAKE.write_asset(data, pose_path())
	if not write_error.is_empty():
		push_error("PoseLab: %s" % write_error)
		return
	print("[poselab] saved %s (frame=%s pony bones=%d anon=%s shots=%s)" % [
		pose_path(), str(data.get("frame", "")),
		(data["pony"]["bones"] as Dictionary).size(),
		"yes" if data.has("anon") else "no", "yes" if data.has("shots") else "no"])
	# The document just written is the new reset reference.
	_capture_reference()


## Bakes the standing asset from the rig's rest pose plus the reference recipe, or saves the
## hand-authored pose for another id. The standing bake applies `apply_reference()` at the
## effective reference config; the game never uses this path.
func _bake_standing() -> void:
	if _pony == null or _pony_skel == null:
		push_error("PoseLab: nothing to bake")
		return
	if preview_size != 1.0:
		print("[poselab] refusing to bake while the preview is %.2f" % preview_size)
		return
	var frame := _pose_frame()
	var data: Dictionary
	if pose_id == "standing":
		var saved := _saved_bone_poses()
		_pony_skel.reset_bone_poses()
		_pony_skel.force_update_all_bone_transforms()
		data = BAKE.capture_asset(_pony_skel, frame, RECIPE.reference_config(), "canon",
			_contact_point(), 1.0, pose_id, _frame_kind())
		_restore_bone_poses(saved)
	else:
		data = BAKE.capture_pose(_pony_skel, frame, _contact_point(), {}, "canon", 1.0,
			pose_id, _frame_kind())
	_attach_scene_blocks(data, frame)
	var write_error := BAKE.write_asset(data, pose_path())
	if write_error.is_empty():
		print("[poselab] baked %s (frame=%s bones=%d)" % [pose_path(), _frame_kind(),
			(data["pony"]["bones"] as Dictionary).size()])
	else:
		print("[poselab] bake failed: %s" % write_error)


## Compares the saved asset with the reference recipe on the rig's rest pose and prints the worst
## joint error.
func _compare_baked() -> void:
	if _pony_skel == null:
		print("[poselab] nothing to compare")
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(pose_path()))
	if not parsed is Dictionary:
		print("[poselab] no readable asset at %s" % pose_path())
		return
	var saved := _saved_bone_poses()
	_pony_skel.reset_bone_poses()
	_pony_skel.force_update_all_bone_transforms()
	var result := BAKE.compare(parsed as Dictionary, _pony_skel, _pose_frame(),
		RECIPE.reference_config(), "canon", 1.0)
	_restore_bone_poses(saved)
	if bool(result.get("ok", false)):
		print("[poselab] compare PASS bones=%d worst=%.5f m / %.4f deg" % [
			int(result.get("bones", 0)), float(result.get("worst_m", 0.0)),
			float(result.get("worst_deg", 0.0))])
	else:
		print("[poselab] compare FAIL %s" % str(result))


## The live local poses, saved and put back around a rest-based bake or compare.
func _saved_bone_poses() -> Array[Transform3D]:
	return _bone_poses(_pony_skel)


## Every local bone pose on one skeleton, for the reset reference.
func _bone_poses(sk: Skeleton3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if sk == null:
		return out
	for bone in sk.get_bone_count():
		out.append(sk.get_bone_pose(bone))
	return out


func _restore_bone_poses(saved: Array[Transform3D]) -> void:
	_restore_bone_poses_for(_pony_skel, saved)


func _restore_bone_poses_for(sk: Skeleton3D, saved: Array) -> void:
	if sk == null:
		return
	for bone in mini(saved.size(), sk.get_bone_count()):
		var at: Transform3D = saved[bone]
		sk.set_bone_pose(bone, at)
	sk.force_update_all_bone_transforms()


## The scene blocks a saved pose carries besides the anchor/root/body: the bed metadata, the Anon
## act body and the authored shots.
func _attach_scene_blocks(data: Dictionary, frame: Transform3D) -> void:
	var kind := _frame_kind()
	if kind == "bed":
		data["bed"] = {"size": var_to_str(_bed_world_size()), "mattress_top": _mattress_y()}
		var shots := {}
		var eye := _anon_eye()
		var eye_frame := Vector3.INF
		if eye.is_finite():
			eye_frame = frame.affine_inverse() * eye
		for entry: Array in SHOT_NODES:
			var node := get_node_or_null(str(entry[0])) as Node3D
			if node != null:
				var shot := frame.affine_inverse() * _global_of(node)
				if str(entry[1]) == "start" and eye_frame.is_finite():
					shot = Transform3D(shot.basis, eye_frame)
				shots[str(entry[1])] = var_to_str(shot)
		if not shots.is_empty():
			data["shots"] = shots
	var rig := _export_anon()
	if rig != null:
		var index := _anons.find(rig)
		data["anon"] = {
			"mode": "act_body",
			"rig": str(rig.name),
			"transform": var_to_str(frame.affine_inverse() * _global_of(rig)),
			"bones": _save_bones(_anon_skels[index], []),
		}


## The rig exported under `anon`. Defaults to ANON_EXPORT_NAME, then the first rig present. A
## `player_body`/`none` pose exports no Anon block.
func _export_anon() -> Node3D:
	if anon_mode != "act_body":
		return null
	for rig in _anons:
		if rig.name == ANON_EXPORT_NAME:
			return rig
	return _anons[0] if not _anons.is_empty() else null


func _load_pose() -> void:
	var source := pose_path()
	if not FileAccess.file_exists(source):
		print("[poselab] no pose at %s" % source)
		return
	var text := FileAccess.get_file_as_string(source)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_error("PoseLab: bad JSON in %s" % source)
		return
	var data: Dictionary = parsed as Dictionary
	var loaded := _load_pose_document(data)
	_prepare_frame_nodes()
	# The preview works from the authored transforms, so a fresh load is always the 1.0 baseline.
	if loaded:
		_capture_reference()
	_preview_originals.clear()
	_apply_preview()
	if loaded:
		print("[poselab] loaded %s (frame %s)" % [source, _frame_kind()])
	else:
		print("[poselab] load failed; the current arrangement is kept")


## The frame named by the asset, the anchor/contact placement and the local-rest deltas.
func _load_pose_document(data: Dictionary) -> bool:
	var asset: Variant = AUTHORED.new()
	var load_error := str(asset.call("load_data", data))
	if not load_error.is_empty():
		print("[poselab] refusing %s: %s" % [pose_path(), load_error])
		return false
	pose_id = str(asset.get("id"))
	frame_kind = str(asset.get("frame"))
	if frame_kind == "ground" and _bed != null:
		_bed.visible = false
	var frame := _pose_frame()
	if _pony != null:
		var root_pose: Transform3D = frame * (asset.call("active_root") as Transform3D)
		_set_global(_pony, root_pose)
		_load_bones(_pony_skel, asset.call("active_bones") as Dictionary)
	var rig := _export_anon()
	if rig != null and not str(asset.call("active_anon_mode")).is_empty():
		var anon_pose: Transform3D = frame * (asset.call("active_anon_transform") as Transform3D)
		_set_global(rig, anon_pose)
		var index := _anons.find(rig)
		_load_bones(_anon_skels[index], asset.call("active_anon_bones") as Dictionary)
	if frame_kind == "bed":
		var shot_data: Dictionary = asset.call("active_shots") as Dictionary
		for entry: Array in SHOT_NODES:
			var key := str(entry[1])
			if not shot_data.has(key):
				continue
			var node := _ensure_shot_node(str(entry[0]))
			_set_global(node, frame * (shot_data[key] as Transform3D))
		_pin_start_shot()
	# The anchor's authored contact is the marker the next save reads. A load must put it back, or a
	# reset to the loaded arrangement would keep a later hand-moved contact.
	var contact := _ensure_contact_marker()
	var contact_at: Vector3 = asset.call("contact_world", frame)
	contact.global_position = contact_at
	_contact_generated = false
	return true


## The shot camera node, created on first load when the scene had none. A load from an authored
## asset must keep its shot block, or a conversion would drop the act camera.
func _ensure_shot_node(node_name: String) -> Node3D:
	var node := get_node_or_null(node_name) as Node3D
	if node != null:
		return node
	var shot := Camera3D.new()
	shot.name = node_name
	shot.fov = 75.0
	add_child(shot)
	_own(shot)
	return shot


## Every skeleton to its imported rest pose, without moving any rig. The bones-only reset works at
## any preview size because it never writes a rig transform.
func _reset_bones() -> void:
	if _pony != null:
		_stop_animation_players(_pony)
	# Reset to the imported rest pose. Writing identity rotations would collapse
	# the mesh, because the glb bakes the rest transform into the bone pose.
	if _pony_skel != null:
		_pony_skel.reset_bone_poses()
		_pony_skel.force_update_all_bone_transforms()
	for rig in _anons:
		_stop_animation_players(rig)
	for sk in _anon_skels:
		if sk != null:
			sk.reset_bone_poses()
			sk.force_update_all_bone_transforms()
	print("[poselab] reset every skeleton to rest; rig transforms unchanged")


## The Reset pony button: the pony's bones and node transform back to the last loaded or saved
## arrangement. A preview scale would make the reference capture ambiguous, so the transform resets
## require the canon preview size.
func _reset_pony() -> void:
	if not _can_reset_rigs():
		return
	if _pony == null:
		print("[poselab] no pony to reset")
		return
	if _pony_skel != null:
		_stop_animation_players(_pony)
		if _reference_pony_bones.size() == _pony_skel.get_bone_count():
			_restore_bone_poses_for(_pony_skel, _reference_pony_bones)
		else:
			_pony_skel.reset_bone_poses()
			_pony_skel.force_update_all_bone_transforms()
	if _reference_pony_valid:
		_set_global(_pony, _reference_pony)
	_restore_preview()
	print("[poselab] pony reset to the loaded pose")


## The Reset Anon button: the exported Anon rig's bones and node transform back to the last loaded
## or saved arrangement.
func _reset_anon() -> void:
	if not _can_reset_rigs():
		return
	var rig := _export_anon()
	if rig == null:
		print("[poselab] no Anon rig to reset")
		return
	_reset_anon_rig(rig)
	_restore_preview()
	print("[poselab] Anon reset to the loaded pose")


## The Reset all button: both rigs, every other Anon, the shot cameras and the Contact marker back
## to the last loaded or saved arrangement.
func _reset_all() -> void:
	if not _can_reset_rigs():
		return
	if _pony != null:
		_stop_animation_players(_pony)
		if _pony_skel != null:
			if _reference_pony_bones.size() == _pony_skel.get_bone_count():
				_restore_bone_poses_for(_pony_skel, _reference_pony_bones)
			else:
				_pony_skel.reset_bone_poses()
				_pony_skel.force_update_all_bone_transforms()
		if _reference_pony_valid:
			_set_global(_pony, _reference_pony)
	for rig in _anons:
		_reset_anon_rig(rig)
	for node: Variant in _reference_shots:
		if is_instance_valid(node):
			var shot_at: Transform3D = _reference_shots[node]
			_set_global(node as Node3D, shot_at)
	var contact := get_node_or_null("Contact") as Node3D
	if contact != null and _reference_contact is Vector3:
		var contact_at: Vector3 = _reference_contact
		contact.global_position = contact_at
	_restore_preview()
	print("[poselab] all rigs, shots and contact reset to the loaded pose")


## The shared Anon reset: the reference bones for one rig and its transform back to the reference.
func _reset_anon_rig(rig: Node3D) -> void:
	if not is_instance_valid(rig):
		return
	var index := _anons.find(rig)
	_stop_animation_players(rig)
	if index >= 0 and index < _anon_skels.size():
		var sk: Skeleton3D = _anon_skels[index]
		if sk != null:
			var saved: Array = _reference_anon_bones.get(rig, [])
			if saved.size() == sk.get_bone_count():
				_restore_bone_poses_for(sk, saved)
			else:
				sk.reset_bone_poses()
				sk.force_update_all_bone_transforms()
	var reference: Variant = _reference_anon.get(rig)
	if reference is Transform3D:
		_set_global(rig, reference)


## The edit stop for a transform reset: the referenced transforms are the canon arrangement, so a
## scaled preview cannot be captured back as the new baseline.
func _can_reset_rigs() -> bool:
	if is_equal_approx(preview_size, 1.0):
		return true
	print("[poselab] set Preview size to 1 before resetting a rig transform")
	return false


## The reset buttons are only allowed at canon preview size, so their final arrangements need no
## preview pass; clear the cached originals so a later preview captures the reset rigs.
func _restore_preview() -> void:
	_preview_originals.clear()


## The last loaded or saved arrangement, in world space. The scene arrangement is the fallback when
## no pose document loads.
func _capture_reference() -> void:
	_reference_pony_valid = is_instance_valid(_pony)
	if _reference_pony_valid:
		_reference_pony = _global_of(_pony)
	_reference_pony_bones = _bone_poses(_pony_skel)
	_reference_anon.clear()
	_reference_anon_bones.clear()
	for index in _anons.size():
		var rig: Node3D = _anons[index]
		if not is_instance_valid(rig):
			continue
		_reference_anon[rig] = _global_of(rig)
		if index < _anon_skels.size():
			_reference_anon_bones[rig] = _bone_poses(_anon_skels[index])
	_reference_shots.clear()
	for entry: Array in SHOT_NODES:
		var node := get_node_or_null(str(entry[0])) as Node3D
		if node != null:
			_reference_shots[node] = _global_of(node)
	var contact := get_node_or_null("Contact") as Node3D
	_reference_contact = contact.global_position if contact != null else null


## One rig's AnimationPlayers, stopped so a rest pose is not immediately overwritten by a clip.
func _stop_animation_players(node: Node) -> void:
	if node == null:
		return
	for ap in node.find_children("*", "AnimationPlayer", true, false):
		(ap as AnimationPlayer).stop()


func _capture() -> void:
	# In the editor the viewport may not render. Capture the JSON now; the editor
	# screenshot is the user's own. The game's capture path is separate.
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var dir := "user://poselab_capture"
	DirAccess.make_dir_recursive_absolute(dir)
	_save_pose()
	var out := dir.path_join("pose_%s.json" % stamp)
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file != null:
		file.store_string(FileAccess.get_file_as_string(pose_path()))
	print("[poselab] capture saved to %s" % out)


func _toggle_colliders() -> void:
	show_colliders = not show_colliders
	for node in find_children("*", "CollisionShape3D", true, false):
		(node as CollisionShape3D).visible = show_colliders
	print("[poselab] colliders=%s" % str(show_colliders))


func _toggle_skeleton() -> void:
	show_skeleton = not show_skeleton
	for node in find_children("*", "Skeleton3D", true, false):
		var sk := node as Skeleton3D
		sk.visible = show_skeleton
		for child in sk.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = show_skeleton
	print("[poselab] skeleton=%s" % str(show_skeleton))


## Selects the pony Skeleton3D in the editor so the bottom Skeleton panel opens
## without hunting through the expanded sub-scene.
func _select_skeleton() -> void:
	if not Engine.is_editor_hint():
		return
	if _pony_skel == null:
		print("[poselab] no pony skeleton")
		return
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(_pony_skel)
	print("[poselab] selected %s" % _pony_skel.name)


func _select_anon_by_name(name: String) -> void:
	if not Engine.is_editor_hint():
		return
	for rig in _anons:
		if rig.name != name:
			continue
		var index := _anons.find(rig)
		if _anon_skels[index] == null:
			print("[poselab] no %s skeleton" % name)
			return
		var selection := EditorInterface.get_selection()
		selection.clear()
		selection.add_node(_anon_skels[index])
		print("[poselab] selected %s" % _anon_skels[index].name)
		return
	print("[poselab] no %s in this scene" % name)


func _select_anon3_skeleton() -> void:
	_select_anon_by_name("Anon3")


## Saves every allowed bone as a `local_rest` delta: `rest.affine_inverse() * pose`.
## `allowed` limits the export to the body bones the runtime bakes; empty means every bone (the
## Anon rig). A rest bone is stored with an identity delta, never skipped: the runtime writes only
## the bones the file holds and never resets the rest.
func _save_bones(sk: Skeleton3D, allowed: Array) -> Dictionary:
	var out := {}
	if sk == null:
		return out
	for i in sk.get_bone_count():
		var name := sk.get_bone_name(i)
		if not allowed.is_empty() and not allowed.has(name):
			continue
		var delta := sk.get_bone_rest(i).affine_inverse() * sk.get_bone_pose(i)
		out[name] = {
			"rotation": _quat_to_str(delta.basis.get_rotation_quaternion().normalized()),
			"position": _vec_to_str(delta.origin),
		}
	return out


## Loads a delta block onto the rig (`rest * delta`).
func _load_bones(sk: Skeleton3D, bones: Variant) -> void:
	if sk == null:
		return
	sk.reset_bone_poses()
	if not bones is Dictionary:
		return
	for bone in (bones as Dictionary):
		var i := sk.find_bone(str(bone))
		if i < 0:
			continue
		var entry: Dictionary = (bones as Dictionary)[bone]
		var rotation_value: Variant = entry.get("rotation")
		var position_value: Variant = entry.get("position")
		# The loader hands typed values; a raw JSON document hands its string form.
		var rotation: Quaternion = rotation_value if rotation_value is Quaternion \
			else _str_to_quat(str(rotation_value))
		var position: Vector3 = position_value if position_value is Vector3 \
			else _str_to_vec(str(position_value))
		var rest := sk.get_bone_rest(i)
		position = rest.basis * position + rest.origin
		rotation = (rest.basis * Basis(rotation)).get_rotation_quaternion().normalized()
		sk.set_bone_pose_rotation(i, rotation)
		sk.set_bone_pose_position(i, position)
		sk.set_bone_pose_scale(i, sk.get_bone_rest(i).basis.get_scale())
	sk.force_update_all_bone_transforms()


func _vec_to_str(value: Vector3) -> String:
	return var_to_str(value)


func _str_to_vec(value: String) -> Vector3:
	if value.is_empty():
		return Vector3.ZERO
	var parsed: Variant = str_to_var(value)
	return parsed if parsed is Vector3 else Vector3.ZERO


func _quat_to_str(value: Quaternion) -> String:
	return var_to_str(value)


func _str_to_quat(value: String) -> Quaternion:
	if value.is_empty():
		return Quaternion.IDENTITY
	var parsed: Variant = str_to_var(value)
	return parsed if parsed is Quaternion else Quaternion.IDENTITY
