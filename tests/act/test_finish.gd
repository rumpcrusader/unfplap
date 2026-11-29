extends "res://mods/unfplap/tests/support/suite.gd"
## The Finish policy: which bed sources hand the pair to the cuddle rejoin, and the rows that close
## it (view, form, grade, consent, place).
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_finish.gd

const FINISH := preload("res://mods/unfplap/act/states/finish.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const REST := preload("res://mods/unfplap/act/rest.gd")
const CONSENT := preload("res://mods/unfplap/act/consent.gd")

const MARE_ID := "finish_mare"


## The meter the rejoin rule reads: one satisfaction value.
class StubReadiness extends READINESS:
	var value := 20.0

	func _init() -> void:
		pass

	func satisfaction() -> float:
		return value


## The bed part's rejoin half without a scene: the real view, form and grade rule.
class StubRest extends REST:
	func _init() -> void:
		pass


## The bound world the view rows read.
class FakeGame extends Node:
	var headset_view := false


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


## Her own stop closes it; a bed the request kept is the only place it can happen.
func _check_place_and_consent() -> void:
	var stopped := _context("cradle")
	check_not_null(stopped.consent.begin_stop("debug"), "the fixture opens one stop")
	check(not _wanted(stopped), "her own stop closes the rejoin")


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
	ctx.mare = _mare
	ctx.mare_id = MARE_ID
	ctx.metrics = Types.ActMetrics.new()
	ctx.metrics.aftercare_min = 10
	ctx.readiness = StubReadiness.new()
	ctx.verdict = Types.ActSummary.new()
	ctx.verdict.skipped = false
	ctx.verdict.grade = "great"
	ctx.consent = CONSENT.new(_mare, null, MARE_ID, "event", null, null, null)
	ctx.consent.start("normal", true)
	ctx.rest = StubRest.new()
	return ctx
