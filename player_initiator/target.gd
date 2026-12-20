extends RefCounted
## The player's proposal path: which mare and pose a press would start, in the one order its cases
## are tried. The cases are mutually exclusive by definition, so there is no venue selector and no
## shared target service: the cradle for a human Anon carrying her, bed-side for a human Anon beside
## her, lying for AnonPony, standing otherwise. Carrying is an explicit hold, so it wins over a
## nearby seated or lying candidate.
##
## The first case that answers wins. A standing candidate that passes every row except the
## footstool returns a blocked proposal, so the hint can name the one missing piece.
##
## A conversation offer names its pose instead of letting the order pick one, so it walks the same
## read for that one pose; the source and the bed stay this file's, not the offer's.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const PlayerBody := preload("../body/player_body.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const Mares := preload("res://mods/unfplap/mares/api.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const PLACE := preload("place.gd")
const SENSOR := preload("sensor.gd")

const CRADLE := "cradle"
const BED_SIDE := "bed_side"
const ALREADY_LYING := "already_lying"


## One proposal in flight: the mare, her id, the pose, the place and the footstool shortfall.
class Proposal extends RefCounted:
	var row: Types.ActReady
	var mare: Node3D
	var id := ""
	var pose := ""
	var source := ""
	var bed: Node3D
	var blocked_need := 0
	var blocked_have := 0

	## True when nothing is missing and a press would call the lock.
	func playable() -> bool:
		return blocked_need <= 0


## The cases in order. Null when no candidate passes.
static func find(mares: Mares) -> Proposal:
	if PlayerBody.bound().is_pony():
		var lying := _lying(mares)
		if lying != null:
			return lying
	else:
		var carried := _cradle(mares)
		if carried != null:
			return carried
		var beside := _bed_side(mares)
		if beside != null:
			return beside
	return _standing(mares)


## The act-ready row for a live body, or null.
static func row_for(mares: Mares, body: Node) -> Types.ActReady:
	for row: Types.ActReady in mares.all_act_ready():
		if row.body == body:
			return row
	return null


## One named pose for one mare, through the same scene read the press runs. The offer carries no
## source or bed: the source follows Anon's form and his arms, and the bed is the one under her or
## the one his carry reaches, exactly as the press resolves them. Null when that pose would not start
## at all.
static func for_pose(mares: Mares, body: Node3D, pose: String) -> Proposal:
	if not is_instance_valid(body):
		return null
	var row := row_for(mares, body)
	if row == null:
		return null
	var handle := SENSOR.handle(row)
	if pose == CATALOG.MISSIONARY:
		var source := _missionary_source(body)
		var bed := WORLD.bed_for_cradle(body) if source == CRADLE else PLACE.resolve_bed(body)
		if bed == null or handle == null:
			return null
		if not PLACE.read(body, handle, pose, source, bed).ok:
			return null
		return _proposal(row, pose, source, bed)
	var read := PLACE.read(body, handle, pose, "", null)
	if read.ok:
		return _proposal(row, pose, "", null)
	if read.need > 0:
		var blocked := _proposal(row, pose, "", null)
		blocked.blocked_need = read.need
		blocked.blocked_have = read.have
		return blocked
	return null


## The missionary source one body would start with. A carried pony fails the seated-bed branch, so
## the carry names the source instead; otherwise the form does, as the press reads it.
static func _missionary_source(body: Node3D) -> String:
	if PlayerBody.bound().is_pony():
		return ALREADY_LYING
	if SENSOR.carried() == body:
		return CRADLE
	return BED_SIDE


## Missionary with her in Anon's own bridal carry: her row is live while he holds her, the bed is the
## one under her or the one his eye reaches, and the start lays her on it.
static func _cradle(mares: Mares) -> Proposal:
	var body := SENSOR.carried()
	if body == null:
		return null
	var row := row_for(mares, body)
	if row == null:
		return null
	var bed := WORLD.bed_for_cradle(body)
	var handle := SENSOR.handle(row)
	if bed == null or handle == null:
		return null
	var read := PLACE.read(body, handle, CATALOG.MISSIONARY, CRADLE, bed)
	if not read.ok:
		return null
	return _proposal(row, CATALOG.MISSIONARY, CRADLE, bed)


## Missionary while a seated human Anon has a pony lying beside him on the same couch.
static func _bed_side(mares: Mares) -> Proposal:
	var partner := SENSOR.beside()
	if partner == null:
		return null
	var row := row_for(mares, partner)
	if row == null:
		return null
	var bed := PLACE.resolve_bed(partner)
	var handle := SENSOR.handle(row)
	if bed == null or handle == null:
		return null
	var read := PLACE.read(partner, handle, CATALOG.MISSIONARY, BED_SIDE, bed)
	if not read.ok:
		return null
	return _proposal(row, CATALOG.MISSIONARY, BED_SIDE, bed)


## Missionary, AnonPony: her posture is what picks the target — the nearest pony already prone on a
## bed inside the view cone.
static func _lying(mares: Mares) -> Proposal:
	var view := SENSOR.view()
	var row := SENSOR.new().lying(mares, view)
	if row == null:
		return null
	var bed := PLACE.resolve_bed(row.body)
	var handle := SENSOR.handle(row)
	if bed == null or handle == null:
		return null
	var read := PLACE.read(row.body, handle, CATALOG.MISSIONARY, ALREADY_LYING, bed)
	if not read.ok:
		return null
	return _proposal(row, CATALOG.MISSIONARY, ALREADY_LYING, bed)


## Standing: walk the rump fan outward and take the first candidate whose rows pass.
## A candidate held back only by its footstool supply ends the search, as the live offer did.
static func _standing(mares: Mares) -> Proposal:
	var view := SENSOR.view()
	var sensor := SENSOR.new()
	PERF.begin("player_scan")
	var rows := sensor.fan(mares, view.eye)
	PERF.end("player_scan")
	for row: Types.ActReady in rows:
		var handle := SENSOR.handle(row)
		if handle == null:
			continue
		var read := PLACE.read(row.body, handle, CATALOG.STANDING, "", null)
		if read.ok:
			return _proposal(row, CATALOG.STANDING, "", null)
		if read.need > 0:
			var blocked := _proposal(row, CATALOG.STANDING, "", null)
			blocked.blocked_need = read.need
			blocked.blocked_have = read.have
			return blocked
	return null


static func _proposal(row: Types.ActReady, pose: String, source: String,
		bed: Node3D) -> Proposal:
	var out := Proposal.new()
	out.row = row
	out.mare = row.body
	out.id = row.id
	out.pose = pose
	out.source = source
	out.bed = bed
	return out
