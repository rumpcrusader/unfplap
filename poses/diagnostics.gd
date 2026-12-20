extends RefCounted
## The pose diagnostics: the base record and the debug rows.

const BASE_INFO := preload("res://mods/unfplap/poses/pose_base_info.gd")
const AUTHORED := preload("res://mods/unfplap/poses/authored_pose.gd")
const RIDE_SWAY := preload("res://mods/unfplap/poses/ride_sway.gd")
const FACESIT_SWAY := preload("res://mods/unfplap/poses/facesit_sway.gd")

var _session: Variant = null
var _assets: Variant = null
var _space: Variant = null


func _init(session: Variant, assets: Variant, space: Variant) -> void:
	_session = session
	_assets = assets
	_space = space


## The release's break: the diagnostics stop pointing at the engine, its asset table and its space.
## The handle that forwards here is made inert by the same release, so no row is ever built again.
func _release_graph() -> void:
	_session = null
	_assets = null
	_space = null


## Which missionary base is in charge and why, in one record; only the debug action reads it.
func debug_base_info() -> BASE_INFO:
	var info := BASE_INFO.new()
	var live_id: String = _assets.live_spec_id()
	var asset: AUTHORED = _assets.readiness_asset()
	info.asset = asset
	info.bones = asset.pony_bones.size()
	info.available = asset.available
	info.error = asset.error
	info.frame = _space.frame(_session._view)
	info.frame_kind = str(_session._view.frame)
	info.shots = asset.has_shots
	info.asset_path = _assets.asset_path_for(live_id)
	info.live_path = info.asset_path
	info.target_path = _assets.asset_path_for(_session._target_id) \
		if _session._target_spec != null else info.live_path
	info.asset_frame = asset.frame
	info.variant = asset.variant
	if live_id.is_empty():
		info.reason = "pose="
	elif info.live_path.is_empty():
		info.reason = "pose=%s" % live_id
	elif not asset.available:
		info.reason = _session.readiness().asset_verdict(live_id).reason
	elif not _space.has_frame(info.frame):
		info.reason = "no %s frame" % str(_session._view.frame)
	elif not asset.usable(str(_session._view.frame)):
		info.reason = _session.readiness().asset_verdict(live_id).reason
	else:
		info.base = "authored"
	return info


## The live contact and face-driver rows: the contact kind and target, the root offset the driver
## writes, and whether the capture has a mouth/opening pair.
func debug_contact_rows() -> Array[String]:
	if _session == null or _session._view == null:
		return []
	var view = _session._view
	var out: Array[String] = ["kind=%s target=%s" % [
		str(view.contact_kind), str(view.contact_target)]]
	if is_instance_valid(_session._pose_node):
		out.append("root offset=%.3f m" % ((_session._pose_node.contact_offset as Vector3).length()))
	if _session._face_driver != null:
		out.append_array(_session._face_driver.debug_rows())
	return out


## Rig, modifier and posture diagnostics: which skeleton the modifier drives, which skeleton every
## mesh is actually bound to, whether the pose survives between frames, and who else is near the bed.
func debug_rows(skeleton: Skeleton3D, info: BASE_INFO) -> Array[String]:
	var pony: Variant = _session._pony()
	var out: Array[String] = []
	var modifier: Variant = _session._pose_node
	var parent: Node = modifier.get_parent() if is_instance_valid(modifier) else null
	out.append("modifier=%s parent=%s match=%s frames=%d weight=%.2f base=%s readback=%.2f°" % [
		"yes" if is_instance_valid(modifier) else "no",
		"%s@%s" % [str(parent.name), str(parent.get_instance_id())] if parent != null else "none",
		"yes" if parent == skeleton else "NO", modifier.diag_frames if is_instance_valid(modifier) else 0,
		modifier.diag_last_weight if is_instance_valid(modifier) else 0.0,
		modifier.diag_last_base if is_instance_valid(modifier) else "",
		modifier.diag_readback_deg if is_instance_valid(modifier) else 0.0])
	var modifiers: Array[String] = []
	for child: Node in skeleton.get_children():
		if child is SkeletonModifier3D:
			var active: Variant = child.get("active")
			var influence: Variant = child.get("influence")
			modifiers.append("%s%s%s" % [
				str(child.name),
				(" active=%s" % str(active)) if active != null else "",
				(" inf=%.2f" % float(influence)) if influence is float else ""])
	out.append("skeleton modifiers=%d [%s]" % [modifiers.size(), ", ".join(modifiers)])
	for child: Node in skeleton.get_children():
		if child is RIDE_SWAY:
			out.append_array((child as RIDE_SWAY).debug_rows())
		elif child is FACESIT_SWAY:
			out.append_array((child as FACESIT_SWAY).debug_rows())
	out.append("hips write check: after_write=%.2f° readback=%.2f° (%s)" % [
		modifier.diag_after_write_deg if is_instance_valid(modifier) else 0.0,
		modifier.diag_readback_deg if is_instance_valid(modifier) else 0.0,
		"write lands, survives" if is_instance_valid(modifier)
			and modifier.diag_after_write_deg < 1.0
			and modifier.diag_readback_deg < 1.0
		else "write lands, lost by next frame" if is_instance_valid(modifier)
			and modifier.diag_after_write_deg < 1.0
		else "write does not land"])
	out.append("pony_skeleton=%s@%s actor=%s paused=%s visible=%s" % [
		str(skeleton.name), str(skeleton.get_instance_id()), str(pony.global_position),
		str(pony.get("motion_paused")), str(pony.visible)])
	var posture: Variant = pony.get("posture")
	if posture != null:
		out.append("posture kind=%s requested=%s phase=%s progress=%.2f ready=%s clip=%s refusal=%s" % [
			str(posture.get("kind")), str(posture.get("requested")), str(posture.get("phase")),
			_num(posture.get("progress")), str(posture.get("ready")), str(posture.get("clip")),
			str(posture.get("refusal"))])
	# Every mesh's own skeleton: a mesh bound elsewhere would follow the game's animation instead of
	# the pose modifier.
	var groups: Dictionary = {}
	for node: Node in pony.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var target: Node = mesh.get_node_or_null(mesh.skeleton) if not mesh.skeleton.is_empty() else null
		var instance := target.get_instance_id() if target != null else 0
		if not groups.has(instance):
			groups[instance] = {"count": 0, "sample": str(mesh.name), "visible": false, "target": target}
		var entry: Dictionary = groups[instance]
		entry["count"] = int(entry["count"]) + 1
		entry["visible"] = bool(entry["visible"]) or mesh.is_visible_in_tree()
	for instance: Variant in groups:
		var entry: Dictionary = groups[instance]
		var target: Variant = entry["target"]
		var hips := Vector3.INF
		if target is Skeleton3D:
			var bone := (target as Skeleton3D).find_bone("pony_hips")
			if bone >= 0:
				hips = (target as Skeleton3D).global_transform * (target as Skeleton3D).get_bone_global_pose(bone).origin
		out.append("mesh_skeleton=%s meshes=%d sample=%s visible=%s hips=%s" % [
			("%s@%s" % [str((target as Node).name), str(instance)]) if target is Node else "none",
			int(entry["count"]), str(entry["sample"]), str(entry["visible"]), str(hips)])
	# Live hips pose vs the authored quaternion: proves whether the modifier's write is what lives.
	var asset: AUTHORED = info.asset
	var hips_bone := skeleton.find_bone("pony_hips")
	if hips_bone >= 0 and asset != null:
		var entry: Variant = asset.pony_bones.get("pony_hips")
		if entry is Dictionary:
			var wanted: Quaternion = (entry as Dictionary)["rotation"]
			var live := skeleton.get_bone_pose_rotation(hips_bone)
			out.append("hips_pose live=%s authored=%s delta=%.1f°" % [
				str(live), str(wanted), rad_to_deg(live.angle_to(wanted))])
	# Nearby ponies, so a body on the bed can be identified as someone else.
	var nearest: Array = []
	var tree: SceneTree = pony.get_tree() if is_instance_valid(pony) else null
	if tree != null:
		for node: Node in tree.get_nodes_in_group("ai_characters"):
			var other := node as Node3D
			if other == null or other == pony:
				continue
			var distance := other.global_position.distance_to(pony.global_position)
			if distance > 4.0:
				continue
			var other_sk: Variant = other.get("skeleton")
			var hips_at := Vector3.INF
			if other_sk is Skeleton3D:
				var b := (other_sk as Skeleton3D).find_bone("pony_hips")
				if b >= 0:
					hips_at = (other_sk as Skeleton3D).global_transform * (other_sk as Skeleton3D).get_bone_global_pose(b).origin
			var posture_value: Variant = other.get("posture")
			if posture_value == null:
				posture_value = other.get("posture_requested")
			nearest.append("%s d=%.1f posture=%s hips=%s" % [
				str(other.name), distance,
				str(posture_value) if posture_value != null else "?", str(hips_at)])
	out.append("nearby=%d %s" % [nearest.size(), "; ".join(nearest)])
	return out


## The live head/eye aim, for a capture of a head that looks away from Anon: the contact and trim,
## the pose's look point, his eye, the native head and the OpenPony face forward, the neck-link
## offsets and the game's attention/eye targets.
func debug_gaze_rows() -> Array[String]:
	var out: Array[String] = []
	var view: Variant = _session._view if _session != null else null
	var node: Variant = _session._pose_node if _session != null else null
	var contact_target := Vector3.INF
	var trims := ""
	if view != null:
		var target: Variant = view.contact_target
		contact_target = target if target is Vector3 else Vector3.INF
		var contact: Variant = view.contact
		trims = str((contact as Dictionary).get("trims", "")) if contact is Dictionary else ""
		out.append("contact=%s trims=%s target=%s" % [
			str(view.contact_kind), trims, str(contact_target)])
	var look := Vector3.INF
	if node != null:
		look = node.look_point
	out.append("look_point=%s" % str(look))
	if node != null and view != null:
		out.append("pose kiss=%.2f kiss_lean=%.1f°" % [
			float(node.kiss_amount), float(node.debug_kiss_lean_deg())])
	var eye := Vector3.INF
	if _session != null and _session._act_body_host != null:
		var value: Variant = _session._act_body_host.eye_transform()
		if value is Transform3D:
			eye = (value as Transform3D).origin
	out.append("act_eye=%s" % str(eye))
	var pony: Variant = _session._pony() if _session != null else null
	if not pony is Node3D:
		return out
	var sk := pony.get("skeleton") as Skeleton3D
	var head := sk.find_bone("pony_head") if sk != null else -1
	if sk != null and head >= 0:
		var native := sk.global_transform * sk.get_bone_global_pose(head)
		out.append("native_head=%s fwd=%s" % [str(native.origin), str(native.basis.z.normalized())])
		var pivot: Variant = pony.get("pivot")
		var pivot_basis: Basis = (pivot as Node3D).global_basis if pivot is Node3D \
			else (pony as Node3D).global_basis
		var rest := sk.get_bone_global_rest(head).basis.orthonormalized()
		var model := sk.global_basis.orthonormalized().inverse()
		var forward_local := (rest.inverse() * (model * -pivot_basis.z)).normalized()
		var face_forward := (native.basis * forward_local).normalized()
		var body_handle: Variant = _session._bindings().body \
			if _session != null and _session._bindings() != null else null
		if body_handle != null:
			var live = body_handle.face_frame(rest, model, native)
			if live != null:
				out.append("body_face=%s fwd=%s up=%s" % [
					str(live.origin), str(live.forward), str(live.up)])
				face_forward = live.forward
		out.append("face_forward=%s" % str(face_forward))
	var boop: Variant = pony.get("boop_node")
	var head_sk: Variant = boop.get("head_skeleton") if boop != null else null
	if head_sk is Skeleton3D:
		var m_head := (head_sk as Skeleton3D).find_bone("mHead")
		if m_head >= 0:
			var face := (head_sk as Skeleton3D).global_transform \
				* (head_sk as Skeleton3D).get_bone_global_pose(m_head)
			out.append("face_head=%s fwd=%s" % [str(face.origin), str(face.basis.z.normalized())])
	var link: Variant = pony.get("neck_link")
	var offsets: Variant = link.get("_offsets") if link != null else null
	out.append("neck_offsets=%d" % ((offsets as Array).size() if offsets is Array else -1))
	var attention: Variant = pony.get("attention")
	if attention != null:
		out.append("attention_eye=%s interest=%s" % [
			str(attention.get("eye_target")), str(attention.get("interest"))])
		out.append("attention_angles=%s" % str(attention.get("last_angles")))
	out.append("attention_target=%s" % _node_point(pony.get("attention_target")))
	out.append("action_gaze_target=%s" % _node_point(pony.get("action_gaze_target")))
	out.append("conversation_target=%s" % _node_point(pony.get("conversation_target")))
	var secondary: Variant = pony.get("secondary")
	if secondary != null:
		out.append("secondary_gaze=%s" % str(secondary.get("gaze_angles")))
	var eye_motion: Variant = pony.get("eye_motion")
	if eye_motion != null:
		out.append("eye_target=%s weight=%s" % [
			str(eye_motion.get("target_world")), str(eye_motion.get("target_weight"))])
	return out


## A game gaze target as a short name and world point, or `none`.
static func _node_point(value: Variant) -> String:
	if not value is Node3D:
		return "none"
	var node := value as Node3D
	return "%s at %s" % [str(node.name), str(node.global_position)]


## Multi-row pose diagnostic for the debug action: base source, asset state, bed frame and where
## the live pose actually put her (world and bed space).
func debug_state_rows(state: int) -> Array[String]:
	var pony: Variant = _session._pony()
	var info := debug_base_info()
	var frame: Transform3D = info.frame
	var out: Array[String] = []
	out.append("pony=%s pose=%s state=%d weight=%.2f" % [
		str(pony.name) if is_instance_valid(pony) else "?", str(_session._view.id), state,
		_session._basis_amount()])
	out.append("base=%s reason=%s %s path=%s frame=%s variant=%s bones=%d missing=%s shots=%s error=%s" % [
		info.base, info.reason, "ok" if info.available else "error",
		info.asset_path, info.asset_frame, info.variant, info.bones,
		str(_session.readiness().rig_verdict("").missing), "yes" if info.shots else "no", info.error])
	var target_path := info.target_path
	if not target_path.is_empty() and target_path != info.asset_path:
		out.append("target=%s" % target_path)
	out.append("frame=%s kind=%s scale=%.2f" % [
		str(frame) if _space.has_frame(frame) else "null", info.frame_kind,
		_body_scale()])
	var sk: Variant = pony.get("skeleton") if is_instance_valid(pony) else null
	if not sk is Skeleton3D:
		return out
	var skeleton := sk as Skeleton3D
	out.append_array(debug_rows(skeleton, info))
	var space := Transform3D.IDENTITY
	if _space.has_frame(frame):
		space = frame.affine_inverse()
	for pair: Array in [["hips", "pony_hips"], ["neck", "pony_neck1"], ["neck_mid", "pony_neck2"],
			["head", "pony_head"], ["hoof_l", "pony_hoof_L"], ["hoof_r", "pony_hoof_R"]]:
		var bone := skeleton.find_bone(str(pair[1]))
		if bone < 0:
			continue
		var world := skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
		var bed := space * world
		out.append("%s world=(%.3f,%.3f,%.3f) bed=(%.3f,%.3f,%.3f)" % [
			str(pair[0]), world.x, world.y, world.z, bed.x, bed.y, bed.z])
	return out


## Absolute body scale from the rig's own pivot, 1.0 when the pony is gone.
func _body_scale() -> float:
	var pony: Variant = _session._pony()
	var value: Variant = pony.get("body_scale") if is_instance_valid(pony) else null
	return float(value) if value != null else 1.0


## Numeric read of a Variant property without tripping over a missing one.
static func _num(value: Variant, fallback := 0.0) -> float:
	return float(value) if value is float or value is int else fallback
