extends RefCounted
## The body-change part's own types: the watcher action, the read side the Act fills and the six
## hooks the Act implements. The part and the Act both import this file; the part's behaviour stays
## in `act/handover.gd`.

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


## The six hooks the body-change part asks the Act for: the scene and input state the part cannot
## own. Every method is a no-op by default, so a suite can drive the handover without a scene.
class Hooks extends RefCounted:
	func release_carry() -> bool:
		return false

	func remember_auto() -> void:
		pass

	func resume_auto() -> void:
		pass

	func sync_hud() -> void:
		pass

	## The Act checks the roster and asks the handover to own the pending body.
	func adopt_pending_body(_body: Node) -> bool:
		return false

	func open_vr() -> void:
		pass


## One form request's typed answer.
class Answer extends RefCounted:
	var ok := false
	var reason := ""
	var message := ""
