extends "res://mods/unfplap/tests/support/suite.gd"
## The consent part: the gate on a dead part, the live switch, her stored keys, the stop it
## opens and the debug panel's forced warning and stop.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_parts_consent.gd

const CONSENT := preload("res://mods/unfplap/act/consent.gd")
const WRITE := preload("res://mods/unfplap/tests/support/config_write.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const BODY_TYPES := preload("res://mods/unfplap/act/body/types.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const FIXTURE := preload("res://mods/unfplap/tests/support/fakes/fake_parts_fixture.gd")

const PONY := "test_mare"

const StubReadiness := FIXTURE.StubReadiness


func run() -> void:
	_check_consent_gate()
	_check_consent_live()
	_check_consent_keys()
	_check_consent_stop()
	_check_consent_actions()
	if failures == 0:
		print("ACT_PARTS_CONSENT_PASS")
	finish()


## The consent part's one body surface: a session over a bare presented body. A null pony is a part
## with no body, which is the ended and key-only cases.
func _session(pony: Node3D) -> SESSION:
	var ctx := T.Context.new()
	ctx.mare_id = PONY
	ctx.mare = BODY.new(pony, PONY, null)
	ctx.player = PLAYER_BODY.new()
	var bindings := BODY_TYPES.BodyBindings.new()
	bindings.mare = ctx.mare
	bindings.player = ctx.player
	bindings.mare_id = ctx.mare_id
	return SESSION.new(bindings, root)


## A part that is not live answers nothing and opens no stop.
func _check_consent_gate() -> void:
	var consent := CONSENT.new(null, null, PONY, "event", null, null)
	check_eq(consent.tick(), CONSENT.NONE, "an ended consent part ticks nothing")
	check_null(consent.begin_stop("smack"), "an ended consent part opens no stop")
	check(not consent.debug_force("stop"), "an ended consent part schedules nothing")


## The swap's live switch: a suspended consent cannot present or queue a warning, and the resume
## returns the same part to the live phase.
func _check_consent_live() -> void:
	var pony := Node3D.new()
	root.add_child(pony)
	var consent := CONSENT.new(_session(pony), null, PONY, "event", null, null)
	consent.start("normal")
	consent.set_live(false)
	check(not consent.debug_force("warning"), "a suspended consent queues no warning")
	check(not consent.debug_force("stop"), "a suspended consent queues no stop")
	check_eq(consent.tick(), CONSENT.NONE, "a suspended consent ticks nothing")
	consent.set_live(true)
	check(consent.debug_force("warning"), "a resumed consent queues the debug warning")
	check_eq(consent.tick(), CONSENT.WARN, "the resumed consent presents the warning")
	consent.set_live(false)
	check_eq(consent.tick(), CONSENT.NONE, "the suspended phase blocks a later warning")
	pony.free()


## Her stored consent keys are read at use from the merged record, so a player edit lands on the
## next command. An empty id consents to nothing.
func _check_consent_keys() -> void:
	var consent := CONSENT.new(null, null, PONY, "event", null, null)
	WRITE.save_consent(PONY, {"oral": true, "anal": false})
	check(consent.allows("oral"), "a stored oral consent reads true")
	check(not consent.allows("anal"), "a stored anal refusal reads false")
	WRITE.save_consent(PONY, {"oral": false, "anal": true})
	check(not consent.allows("oral"), "a stored oral refusal reads false")
	check(consent.allows("anal"), "a stored anal consent reads true")
	var empty := CONSENT.new(null, null, "", "event", null, null)
	check(not empty.allows("oral"), "an empty mare id consents to nothing")


## A warning presents once, a stop waits for the next frame and a stop is its own fact.
func _check_consent_stop() -> void:
	var pony := Node3D.new()
	root.add_child(pony)
	var consent := CONSENT.new(_session(pony), null, PONY, "event", null, null)
	var readiness := StubReadiness.new()
	readiness.warning = 1
	readiness.distress_now = 5.0
	consent.bind_readiness(readiness)
	consent.start("normal")
	check_eq(consent.tick(), CONSENT.WARN, "a rising meter warning presents")
	check_eq(readiness.cues.size(), 1, "the warning writes her one cue")
	check_eq(consent.tick(), CONSENT.NONE, "the same warning does not present twice")
	consent.reset()
	readiness.stopped_now = true
	check_eq(consent.tick(), CONSENT.STOP, "a stopped meter is a stop")
	check_eq(consent.stop_kind, "readiness", "the stop names the meter")
	readiness.stopped_now = false
	consent.reset()
	var stop := consent.begin_stop("debug", 7.0)
	check_not_null(stop, "a live part opens one stop")
	check_eq(consent.stop_kind, "debug", "the manual stop keeps its reason")
	check(consent.stopped_by_her, "she is marked stopped")
	check_approx(stop.distress, 7.0, "the stop keeps the caller's distress")
	check_eq(stop.tolerance, "normal", "the stop keeps her tolerance")
	check_null(consent.begin_stop("again"), "a second stop is refused")
	consent.end_act()
	check_eq(consent.tick(), CONSENT.NONE, "an ended part ticks nothing")
	pony.free()


## The debug panel's forced warning and stop land on the next tick, once.
func _check_consent_actions() -> void:
	var pony := Node3D.new()
	root.add_child(pony)
	var consent := CONSENT.new(_session(pony), null, PONY, "event", null, null)
	consent.start("normal")
	check(consent.debug_force("warning"), "the debug warning is queued")
	check_eq(consent.tick(), CONSENT.WARN, "the debug warning presents")
	check(consent.debug_force("stop"), "the debug stop is queued")
	check_eq(consent.tick(), CONSENT.STOP, "the debug stop applies")
	check_eq(consent.stop_kind, "debug", "the debug stop names itself")
	pony.free()
