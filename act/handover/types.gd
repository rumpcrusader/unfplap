extends RefCounted
## The body-change part's own types: the watcher action, the read side the Act fills and the
## release/resume seams the Act implements. The part and the Act both import this file; the part's
## behaviour stays in `act/handover.gd`.

const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")


## What the Act does after one watcher tick.
enum Action { NONE, SUSPEND, RESUME, FAIL, END_RESTORE }


## The read side the Act fills. One record per act, reused; the Act updates the live values every
## step and binds the presentation writes once, at construction.
class Reads extends RefCounted:
	var pony: Node3D = null
	var mare_id := ""
	var event_id := ""
	## The live pose id, so a resume rebuilds the pose the act was in, not the request's.
	var pose_id := ""
	## The Act is in a live phase: not ended, not suspended by a swap and not returning.
	var live := true
	## The Act is in its restore window.
	var restoring := false
	## The Act is in the ACTIVE phase, the only one the form interaction runs in.
	var active := false
	var depth := 0.0
	var climaxes := 0
	var max_climaxes := 0
	var satisfaction := 0.0
	var cue := ""
	var now := 0.0
	var reaction_max_age := 0.0
	## The form beat's writes; missing callables are no-ops.
	var set_face := Callable()
	var add_heat := Callable()
	var set_cue := Callable()
	var set_status := Callable()
	## One finished player line, for the readiness meter's talk scoring.
	var score_talk := Callable()
	## The act's dialogue channel.
	var dialogue: DIALOGUE = null


## The ordered release/resume seams the Act implements. Every method is a no-op by default, so a
## suite can drive the handover without a scene.
class Swap extends RefCounted:
	## Break the owner's back-reference to this adapter before the Act frees its parts.
	func release_graph() -> void:
		pass

	func attach_to_world() -> void:
		pass

	func release_carry() -> bool:
		return false

	func release_contacts() -> void:
		pass

	func remember_auto() -> void:
		pass

	func release_act_body() -> void:
		pass

	func release_scene() -> void:
		pass

	func release_swap_pose() -> void:
		pass

	func restore_camera() -> void:
		pass

	func stop_breath() -> void:
		pass

	func resume_body() -> void:
		pass

	func prepare_anatomy_act() -> void:
		pass

	func apply_resume_settings() -> void:
		pass

	func rebind_reactions() -> void:
		pass

	func rebuild_act_pose() -> void:
		pass

	func reset_visual_for_form() -> void:
		pass

	func reset_pelvis() -> void:
		pass

	func reset_lean() -> void:
		pass

	func open_camera() -> void:
		pass

	func reset_wings() -> void:
		pass

	func claim_nav() -> void:
		pass

	func pause_face_turn() -> void:
		pass

	func reset_face() -> void:
		pass

	func apply_pose_change() -> void:
		pass

	func begin_integrations() -> void:
		pass

	func sync_hud() -> void:
		pass

	func resume_auto() -> void:
		pass

	func rebind_body() -> void:
		pass

	## Adopt a body whose spawn hook was late. False means the roster has not seen it yet.
	func adopt_pending_body(_body: Node) -> bool:
		return false


## One form request's typed answer.
class Answer extends RefCounted:
	var ok := false
	var reason := ""
	var message := ""
