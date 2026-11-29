extends RefCounted
## The act's host boundary: the callables the Act binds once for the parts, and the typed helpers
## over them. A part holds the host and calls the action it needs; an unbound callback is a no-op,
## so a suite binds only what it exercises. One instance per act, never allocated per frame.

## The three meter touch verbs; the act decides which one the event was.
var on_caress := Callable()
var on_kiss := Callable()
var on_smack := Callable()
## A kiss or a smack also makes the anatomy mesh react, because the act already knows the kind.
var on_anatomy_react := Callable()
## The reactions' smack impact, for the jiggle and the rump blush fan-out.
var on_smack_hit := Callable()
## Services and write-backs that stay runtime-owned.
var neck_point := Callable()
var set_look := Callable()
var set_forced_glance := Callable()
var set_camera_basis_ready := Callable()
var set_head_back := Callable()
## The render frame's look write; the camera hands it the point and the two weights.
var aim_look := Callable()
## The live conversation director, or absent outside a scene.
var director := Callable()
## The act's processed-time clock, so line pacing freezes with the tree.
var now := Callable()
## The presentation and input dispatch the runtime still owns.
var play_mouth_kiss := Callable()
## The oral edge's speech stop and mouth viseme, fired by its authored events.
var speech_stop := Callable()
var set_mouth_viseme := Callable()
var act_actions_allowed := Callable()
var auto_panel_open := Callable()
var view := Callable()
var missionary_anon := Callable()
var missionary_face_point := Callable()
## The missionary gaze target (the authored Anon's face), owned by the anatomy bridge.
var gaze_point := Callable()
var free_look_rotation := Callable()
var desktop_pose_driver := Callable()
var cuddle_active := Callable()
var free_of_affection := Callable()
var pause_face_turn := Callable()
var restore_face_turn := Callable()
## Shared act-level ownership of the game's excitement Beat. A service acquires a named hold; the
## runtime restores the Beat's original pause state when the last holder releases.
var hold_excitement := Callable()
var release_excitement := Callable()
## Whether a named external mod is loaded this launch.
var mod_enabled := Callable()
## The opaque host handle for the Anon pose-driver write-backs.
var pose_host := Callable()
func neck_midpoint() -> Vector3:
	if neck_point.is_valid():
		var at: Variant = neck_point.call()
		if at is Vector3:
			return at
	return Vector3.INF


## Write the player look back through the runtime, which owns the captured snapshot.
func write_look(yaw: float, pitch: float) -> void:
	if set_look.is_valid():
		set_look.call(yaw, pitch)


func write_forced_glance(side: String) -> void:
	if set_forced_glance.is_valid():
		set_forced_glance.call(side)


func mark_camera_basis_ready() -> void:
	if set_camera_basis_ready.is_valid():
		set_camera_basis_ready.call()


func clock() -> float:
	return float(now.call()) if now.is_valid() else 0.0


## One readiness touch event of `kind` (`caress`, `kiss`, `smack`).
func touch(kind: String) -> void:
	match kind:
		"caress":
			if on_caress.is_valid():
				on_caress.call()
		"kiss":
			if on_kiss.is_valid():
				on_kiss.call()
		"smack":
			if on_smack.is_valid():
				on_smack.call()
	if kind in ["kiss", "smack"] and on_anatomy_react.is_valid():
		on_anatomy_react.call()


## One smack impact of `strength`, for the jiggle and rump blush fan-out.
func smack_hit(strength: float) -> void:
	if on_smack_hit.is_valid():
		on_smack_hit.call(strength)


## The one live act view, or null outside an act.
func view_controller() -> Variant:
	return view.call() if view.is_valid() else null


## The game's desktop pose driver, or null when the avatar has none.
func pose_driver() -> Variant:
	return desktop_pose_driver.call() if desktop_pose_driver.is_valid() else null


## The host handle for pose-driver write-backs, or null.
func driver_host() -> Variant:
	return pose_host.call() if pose_host.is_valid() else null


## Hold the face turn for the act. A missing callback is a no-op.
func pause_face(force := false) -> void:
	if pause_face_turn.is_valid():
		pause_face_turn.call(force)


func restore_face() -> void:
	if restore_face_turn.is_valid():
		restore_face_turn.call()


## Acquire the act-level excitement Beat hold for `owner`.
func hold_beat(owner: String) -> void:
	if hold_excitement.is_valid():
		hold_excitement.call(owner)


## Release `owner`'s excitement Beat hold; the runtime restores the Beat after the last release.
func release_beat(owner: String) -> void:
	if release_excitement.is_valid():
		release_excitement.call(owner)


## Whether the external mod `id` is active this launch. A missing callback reads as inactive.
func mod_active(id: String) -> bool:
	if mod_enabled.is_valid():
		return bool(mod_enabled.call(id))
	return false


## A host value that may be missing: `null` outside a scene, so a caller tests it.
func call_value(callback: Callable, fallback: Variant = null) -> Variant:
	return callback.call() if callback.is_valid() else fallback


func missionary_body() -> Variant:
	return missionary_anon.call() if missionary_anon.is_valid() else null
