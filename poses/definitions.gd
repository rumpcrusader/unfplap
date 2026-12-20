extends RefCounted
## The one pose metadata registry. Each row is owned by its pose file; this file only collects and
## validates them. Public to the modules that need pose availability without running a pose.

const MISSIONARY_DEF := preload("res://mods/unfplap/poses/defs/missionary.gd")
const STANDING_DEF := preload("res://mods/unfplap/poses/defs/standing.gd")
const STANDING_ORAL_DEF := preload("res://mods/unfplap/poses/defs/standing_oral.gd")
const BED_FACESIT_DEF := preload("res://mods/unfplap/poses/defs/bed_facesit.gd")
const COWGIRL_DEF := preload("res://mods/unfplap/poses/defs/cowgirl.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const MISSIONARY := CATALOG.MISSIONARY
const STANDING := CATALOG.STANDING
const STANDING_ORAL := CATALOG.STANDING_ORAL
const BED_FACESIT := CATALOG.BED_FACESIT
const COWGIRL := CATALOG.COWGIRL

const CLASSES: Array = [MISSIONARY_DEF, STANDING_DEF, STANDING_ORAL_DEF, BED_FACESIT_DEF, COWGIRL_DEF]
const START_SETUPS := ["bed_stand_up", "standing_place"]
const NO_SCENE := {
	"frame": "", "requires_bed": false, "sources": [],
	"stool": false, "standing_free": false,
}
const NO_START := {"setup": ""}

const MODIFIER_PROFILES := {
	"missionary": ["prone_sway", "tail_lay", "hair_jolt", "tail_jolt"],
	"standing": ["body_sway", "ear_twitch", "tail", "hair_jolt", "tail_jolt"],
	"facesit": ["facesit_sway", "tail", "hair_jolt", "tail_jolt"],
	"cowgirl": ["ride_sway", "tail", "hair_jolt", "tail_jolt"],
}

static var _rows: Dictionary = {}
static var _built := false


static func _build() -> void:
	if _built:
		return
	_built = true
	for script: Variant in CLASSES:
		var made: Variant = (script as GDScript).new()
		if made == null or not made.has_method("spec"):
			continue
		var row: Dictionary = made.spec()
		if row.is_empty():
			continue
		_rows[str(row.get("id", ""))] = row


static func ids() -> Array[String]:
	return [CATALOG.MISSIONARY, CATALOG.STANDING, CATALOG.STANDING_ORAL,
		CATALOG.BED_FACESIT, CATALOG.COWGIRL]


static func spec(id: String) -> Dictionary:
	_build()
	return _rows.get(id, {})


## The built id -> row table. The validators read it once; callers never write it.
static func table() -> Dictionary:
	_build()
	return _rows


static func scene(id: String) -> Dictionary:
	var row := spec(id)
	var block: Variant = row.get("scene")
	return block if block is Dictionary else NO_SCENE


static func start(pose: String) -> Dictionary:
	var row := spec(pose)
	var block: Variant = row.get("start")
	return block if block is Dictionary else NO_START


static func start_setup(pose: String) -> String:
	return str(start(pose).get("setup", ""))


static func is_public(id: String) -> bool:
	return bool(spec(id).get("public", false))


static func is_offerable(id: String) -> bool:
	return bool(spec(id).get("offerable", false))


## The next bed pose in the explicit Z cycle, or "" when the pose declares none.
static func next_cycle(id: String) -> String:
	return str(spec(id).get("cycle_next", ""))


static func supports(id: String, form: String, view: String) -> bool:
	var row := spec(id)
	var forms_value: Variant = row.get("forms")
	var views_value: Variant = row.get("views")
	return forms_value is Array and form in (forms_value as Array) \
		and views_value is Array and view in (views_value as Array)
