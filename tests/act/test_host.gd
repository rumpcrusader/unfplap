extends "res://mods/unfplap/tests/support/suite.gd"
## The act's host boundary: which callback each verb reaches, the write-backs and the values a
## missing callback answers.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_host.gd

const HOST := preload("res://mods/unfplap/act/host.gd")



class Sink extends RefCounted:
	var look_yaw := 0.0
	var look_pitch := 0.0
	var glance := ""
	var basis_ready := 0
	var neck := Vector3(1.0, 2.0, 3.0)
	var touch_kind := ""
	var touch_calls := 0
	var anatomy_reacts := 0
	var impact_strength := 0.0
	var paused := false
	var restored := 0
	var mod_active := false

	func mod_on(_id: String) -> bool:
		return mod_active

	func look(yaw: float, pitch: float) -> void:
		look_yaw = yaw
		look_pitch = pitch

	func force_glance(side: String) -> void:
		glance = side

	func mark_ready() -> void:
		basis_ready += 1

	func neck_point() -> Vector3:
		return neck

	func clock_now() -> float:
		return 7.5

	func touch_event(kind: String) -> void:
		touch_kind = kind
		touch_calls += 1

	func impact(strength: float) -> void:
		impact_strength = strength

	func react() -> void:
		anatomy_reacts += 1

	func pause(on: bool) -> void:
		paused = on

	func restore() -> void:
		restored += 1

	func host() -> Variant:
		return self


func run() -> void:
	var host := HOST.new()
	check(is_zero_approx(host.clock()), "the line clock starts at zero")
	check(not host.director.is_valid(), "the director callback starts absent")
	check(not host.now.is_valid(), "the clock callback starts absent")
	check(not host.neck_point.is_valid(), "neck callback starts absent")
	check(not host.set_look.is_valid(), "look write-back starts absent")

	host.write_look(1.0, 2.0)
	host.write_forced_glance("L")
	host.mark_camera_basis_ready()
	check(host.neck_midpoint() == Vector3.INF, "absent neck callback returns infinity")

	var sink := Sink.new()
	host.set_look = Callable(sink, "look")
	host.set_forced_glance = Callable(sink, "force_glance")
	host.set_camera_basis_ready = Callable(sink, "mark_ready")
	host.neck_point = Callable(sink, "neck_point")
	host.now = Callable(sink, "clock_now")
	host.write_look(0.4, -0.2)
	check(is_equal_approx(sink.look_yaw, 0.4) and is_equal_approx(sink.look_pitch, -0.2),
		"the look write-back keeps yaw and pitch")
	host.write_forced_glance("R")
	check(sink.glance == "R", "the glance write-back keeps the side")
	host.mark_camera_basis_ready()
	check(sink.basis_ready == 1, "the basis write-back fires once")
	check(host.neck_midpoint() == sink.neck, "the neck callback returns the point")
	check(is_equal_approx(host.clock(), 7.5), "the clock callback supplies the act clock")

	check(not host.on_caress.is_valid() and not host.on_kiss.is_valid()
		and not host.on_smack.is_valid() and not host.on_anatomy_react.is_valid(),
		"the touch callbacks start absent")
	host.touch("caress")
	host.smack_hit(0.4)
	host.pause_face(true)
	host.restore_face()
	check(host.driver_host() == null, "an absent pose host returns null")
	check(not host.mod_active("kissing"), "an absent mod gate reads as inactive")
	check(host.view_controller() == null, "an absent view callback returns null")
	check(host.pose_driver() == null, "an absent pose driver returns null")
	host.on_caress = Callable(sink, "touch_event").bind("caress")
	host.on_kiss = Callable(sink, "touch_event").bind("kiss")
	host.on_smack = Callable(sink, "touch_event").bind("smack")
	host.on_anatomy_react = Callable(sink, "react")
	host.on_smack_hit = Callable(sink, "impact")
	host.mod_enabled = Callable(sink, "mod_on")
	host.pause_face_turn = Callable(sink, "pause")
	host.restore_face_turn = Callable(sink, "restore")
	host.pose_host = Callable(sink, "host")
	host.touch("kiss")
	check(sink.touch_calls == 1 and sink.touch_kind == "kiss",
		"a kiss reaches its own verb")
	check(sink.anatomy_reacts == 1, "a kiss reacts the anatomy mesh")
	host.touch("caress")
	check(sink.touch_calls == 2 and sink.touch_kind == "caress",
		"a caress reaches its own verb")
	check(sink.anatomy_reacts == 1, "a caress reacts no anatomy")
	host.touch("smack")
	check(sink.touch_calls == 3 and sink.anatomy_reacts == 2,
		"a smack reaches the meter and the anatomy")
	host.touch("unknown")
	check(sink.touch_calls == 3, "an unknown kind dispatches nothing")
	host.smack_hit(0.25)
	check(is_equal_approx(sink.impact_strength, 0.25), "the smack callback receives the strength")
	host.pause_face(true)
	check(sink.paused, "the face-turn pause callback receives the force flag")
	host.restore_face()
	check(sink.restored == 1, "the face-turn restore callback fires once")
	check(not host.mod_active("kissing"), "the mod gate reports an inactive mod")
	sink.mod_active = true
	check(host.mod_active("kissing"), "the mod gate reports an active mod")
	check(host.driver_host() == sink, "the pose host callback returns the host")

	finish()
