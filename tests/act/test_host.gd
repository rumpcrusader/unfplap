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
	var touch_kind := ""
	var touch_calls := 0
	var anatomy_reacts := 0
	var impact_strength := 0.0
	var mod_active := false
	var beat_owner := ""

	func mod_on(_id: String) -> bool:
		return mod_active

	func hold_beat(owner: String) -> void:
		beat_owner = owner

	func release_beat(_owner: String) -> void:
		beat_owner = ""

	func panel_open() -> bool:
		return true

	func look(yaw: float, pitch: float) -> void:
		look_yaw = yaw
		look_pitch = pitch

	func force_glance(side: String) -> void:
		glance = side

	func mark_ready() -> void:
		basis_ready += 1

	func clock_now() -> float:
		return 7.5

	func touch_event(kind: String) -> void:
		touch_kind = kind
		touch_calls += 1

	func impact(strength: float) -> void:
		impact_strength = strength

	func react() -> void:
		anatomy_reacts += 1


func run() -> void:
	var host := HOST.new()
	check(is_zero_approx(host.clock()), "the line clock starts at zero")
	check(not host.director.is_valid(), "the director callback starts absent")
	check(not host.now.is_valid(), "the clock callback starts absent")
	check(not host.set_look.is_valid(), "look write-back starts absent")

	host.write_look(1.0, 2.0)
	host.write_forced_glance("L")
	host.mark_camera_basis_ready()

	var sink := Sink.new()
	host.set_look = Callable(sink, "look")
	host.set_forced_glance = Callable(sink, "force_glance")
	host.set_camera_basis_ready = Callable(sink, "mark_ready")
	host.now = Callable(sink, "clock_now")
	host.write_look(0.4, -0.2)
	check(is_equal_approx(sink.look_yaw, 0.4) and is_equal_approx(sink.look_pitch, -0.2),
		"the look write-back keeps yaw and pitch")
	host.write_forced_glance("R")
	check(sink.glance == "R", "the glance write-back keeps the side")
	host.mark_camera_basis_ready()
	check(sink.basis_ready == 1, "the basis write-back fires once")
	check(is_equal_approx(host.clock(), 7.5), "the clock callback supplies the act clock")

	check(not host.on_caress.is_valid() and not host.on_kiss.is_valid()
		and not host.on_smack.is_valid() and not host.on_anatomy_react.is_valid(),
		"the touch callbacks start absent")
	host.touch("caress")
	host.smack_hit(0.4)
	check(not host.mod_active("kissing"), "an absent mod gate reads as inactive")
	check(host.pose_driver() == null, "an absent pose driver returns null")
	host.on_caress = Callable(sink, "touch_event").bind("caress")
	host.on_kiss = Callable(sink, "touch_event").bind("kiss")
	host.on_smack = Callable(sink, "touch_event").bind("smack")
	host.on_anatomy_react = Callable(sink, "react")
	host.on_smack_hit = Callable(sink, "impact")
	host.mod_enabled = Callable(sink, "mod_on")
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
	check(not host.mod_active("kissing"), "the mod gate reports an inactive mod")
	sink.mod_active = true
	check(host.mod_active("kissing"), "the mod gate reports an active mod")
	host.hold_excitement = Callable(sink, "hold_beat")
	host.release_excitement = Callable(sink, "release_beat")
	host.hold_beat("kissing")
	check(sink.beat_owner == "kissing", "the Beat hold reaches the shared timer")
	host.release_beat("kissing")
	check(sink.beat_owner.is_empty(), "the Beat release reaches the shared timer")
	host.auto_panel_open = Callable(sink, "panel_open")
	check(bool(host.call_value(host.auto_panel_open, false)),
		"the auto panel state reads through the host")

	finish()
