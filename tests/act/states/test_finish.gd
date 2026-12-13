extends "res://mods/unfplap/tests/support/suite.gd"
## The Finish policy: which bed sources hand the pair to the cuddle rejoin, and the rows that close
## it (view, form, grade, consent, place).
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/states/test_finish.gd

const FINISH := preload("res://mods/unfplap/act/states/finish.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const CONSENT := preload("res://mods/unfplap/act/consent.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const BODY_OPS := preload("res://mods/unfplap/tests/support/fakes/fake_body_ops.gd")
const POSES := preload("res://mods/unfplap/act/pose/session.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")

const MARE_ID := "finish_mare"


## The meter the rejoin rule reads: one satisfaction value.
class StubReadiness extends READINESS:
	var value := 20.0

	func _init() -> void:
		pass

	func satisfaction() -> float:
		return value


## The bound world the view rows read.
class FakeGame extends Node:
	var headset_view := false


## The session's one exit surface, recorded so the teardown order is one assert.
class RecordingSession extends SESSION:
	var log: Array[String] = []

	func begin_exit() -> void:
		log.append("begin_exit")

	func exit_parts() -> void:
		log.append("exit_parts")

	func exit_end() -> void:
		log.append("exit_end")

	func release_graph() -> void:
		log.append("release_graph")

	func face_post_act(_summary: Types.ActSummary, _tolerance: String, _stopped: bool,
			_satisfied: float, _aftercare_min: float) -> void:
		log.append("face_post_act")


## The HUD calls Finish makes on a ready world.
class StubHud extends HUD:
	func _init() -> void:
		pass

	func act_inventory(_hidden: bool) -> void:
		pass

	func hide_act() -> void:
		pass

	func hide_all() -> void:
		pass


var _world: FakeGame
var _rig: Node3D
var _mare: Node3D
var _bed: Node3D


func before() -> void:
	_world = FakeGame.new()
	root.add_child(_world)
	_rig = Node3D.new()
	root.add_child(_rig)
	_mare = Node3D.new()
	root.add_child(_mare)
	_bed = Node3D.new()
	root.add_child(_bed)
	WORLD.bind_world(_world)
	WORLD.bind_player(_rig)


func teardown() -> void:
	WORLD.unbind()
	for node: Node in [_bed, _mare, _rig, _world]:
		if is_instance_valid(node):
			node.free()


func run() -> void:
	_check_bed_sources()
	_check_view_and_form()
	_check_grade()
	_check_place_and_consent()
	_check_finish_teardown()
	_check_post_act_face()
	if failures == 0:
		print("ACT_FINISH_PASS")
	finish()


## Every bed source the offer can produce rejoins; nothing else does.
func _check_bed_sources() -> void:
	for source: String in ["cradle", "bed_side", "already_lying"]:
		check(_wanted(_context(source)), "a good %s act hands the pair to the rejoin" % source)
	check(not _wanted(_context("")), "a standing act never rejoins")
	check(not _wanted(_context("cradle"), "ground"), "a ground-frame act never rejoins")
	var no_bed := _context("cradle")
	no_bed.request.bed = null
	check(not _wanted(no_bed), "a cradle without a bed never rejoins")


## A headset and an AnonPony act are the two views the rejoin cannot use.
func _check_view_and_form() -> void:
	var pony := _context("cradle")
	pony.metrics.player_pony = true
	check(not _wanted(pony), "an AnonPony act never rejoins")
	_world.headset_view = true
	check(not _wanted(_context("cradle")), "a headset act never rejoins")
	_world.headset_view = false


## A bad grade closes it; a skipped summary falls back to the aftercare floor.
func _check_grade() -> void:
	var bad := _context("cradle")
	bad.verdict.grade = "bad"
	check(not _wanted(bad), "a bad grade closes the rejoin")
	var skipped := _context("cradle")
	skipped.verdict.skipped = true
	skipped.readiness.value = 5.0
	check(not _wanted(skipped), "a skipped summary below the aftercare floor closes the rejoin")
	skipped.readiness.value = 12.0
	check(_wanted(skipped), "a skipped summary at the aftercare floor still rejoins")
	var neutral := _context("cradle")
	neutral.verdict.grade = "neutral"
	check(_wanted(neutral), "a neutral verdict still rejoins")


## Her own stop starts the post-stop tail tuck on her body and no aftercare beat; a good end is
## the other branch, covered by the post-act face.
func _check_place_and_consent() -> void:
	var stopped := _context("cradle")
	check_not_null(stopped.consent.begin_stop("debug"), "the fixture opens one stop")
	check(not _wanted(stopped), "her own stop closes the rejoin")
	var finish := FINISH.new(Types.FinishReason.STOPPED)
	finish.call("_post_act", stopped)
	var tuck: Node = _mare.get_node_or_null("UnfplapTailTuck")
	check_not_null(tuck, "her own stop starts the tail tuck on her body")
	check_null(_mare.get_node_or_null("UnfplapAftercare"), "her own stop starts no aftercare beat")
	if tuck != null:
		check_same(tuck.get("body"), stopped.mare, "the tail tuck holds the body handle")
		tuck.free()


## Finish's one session exit: begin_exit first, then the release halves around the scene give-back,
## and the graph break last.
func _check_finish_teardown() -> void:
	var ctx: T.Context = _context("")
	ctx.request.bed = null
	ctx.pose = POSES.new(null, ctx)
	ctx.hud = StubHud.new()
	var session := RecordingSession.new(ctx.mare, ctx.player, BODY_OPS.new())
	ctx.body_session = session
	var finish := FINISH.new(Types.FinishReason.ABORTED)
	finish.enter(ctx)
	check_eq(session.log, ["begin_exit"], "Finish.enter begins the one exit first")
	check(not ctx.done, "begin_exit does not finish the act by itself")
	finish.call("_release", ctx)
	check_eq(session.log, ["begin_exit", "exit_parts", "exit_end", "release_graph"],
		"the parts release, the scene gives back and the graph breaks in order")
	check_null(ctx.body_session, "the release clears the finished session handle")
	var hud: StubHud = ctx.hud
	ctx.hud = null
	hud.free()


## The post-act face is a session verb, and it still lands after the parts were released.
func _check_post_act_face() -> void:
	var ctx: T.Context = _context("")
	ctx.request.bed = null
	var session := RecordingSession.new(ctx.mare, ctx.player, BODY_OPS.new())
	ctx.body_session = session
	session.exit_parts()
	var finish := FINISH.new(Types.FinishReason.COMPLETED)
	finish.call("_post_act", ctx)
	check_eq(session.log, ["exit_parts", "face_post_act"],
		"the post-act face lands after the parts released")
	var beat: Node = _mare.get_node_or_null("UnfplapAftercare")
	check_not_null(beat, "the aftercare beat starts on her body")
	check(_mare.has_meta("sex_aftercare"), "the beat marks her in aftercare")
	if beat != null:
		check_same(beat.get_parent(), _mare, "the aftercare beat parents under her body")
		check_same(beat.get("body"), ctx.mare, "the aftercare beat holds the body handle")
		beat.free()


func _wanted(ctx: T.Context, frame := "bed") -> bool:
	var finish := FINISH.new(Types.FinishReason.COMPLETED)
	return bool(finish.call("_rejoin_wanted", ctx, frame))


func _context(source: String) -> T.Context:
	var ctx := T.Context.new()
	ctx.request = Types.ActStartRequest.new()
	ctx.request.mare = _mare
	ctx.request.mare_id = MARE_ID
	ctx.request.pose = CATALOG.MISSIONARY
	ctx.request.source = source
	ctx.request.bed = _bed
	ctx.request.serial = 3
	ctx.mare = BODY.new(_mare, MARE_ID, null)
	ctx.player = PLAYER_BODY.new(_rig, _rig)
	ctx.mare_id = MARE_ID
	ctx.metrics = Types.ActMetrics.new()
	ctx.metrics.aftercare_min = 10
	ctx.readiness = StubReadiness.new()
	ctx.verdict = Types.ActSummary.new()
	ctx.verdict.skipped = false
	ctx.verdict.grade = "great"
	ctx.consent = CONSENT.new(SESSION.new(ctx.mare, ctx.player, BODY_OPS.new()), null, MARE_ID,
		"event", null, null)
	ctx.consent.start("normal")
	return ctx
