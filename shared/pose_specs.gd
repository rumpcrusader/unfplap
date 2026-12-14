extends RefCounted
## The static pose capability table: one row per pose the act can run. Pure data: no service, no
## settings read, no FileAccess and no scene.
##
## The profile vocabulary is fixed: add keys, never rename one, and extend the required-key list
## with a new key.

const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

## The catalog owns the ids; these names keep this table readable and stay the same values.
const MISSIONARY := CATALOG.MISSIONARY
const STANDING := CATALOG.STANDING
## The standing oral pose: an internal procedural delta on `standing`. It is reached only by the
## authored oral edges, is not an offer and has no settings template of its own.
const STANDING_ORAL := CATALOG.STANDING_ORAL
## The internal bed face-sit: its own authored bed asset, reached only by the debug pair edge. It
## shares the missionary settings block and has no row of its own.
const BED_FACESIT := CATALOG.BED_FACESIT
## The internal bed cowgirl: its own authored bed asset, reached only by its edge pair. It shares
## the missionary settings block and recipe.
const COWGIRL := CATALOG.COWGIRL

## The closed act-start vocabulary: `setup` names the runtime placement adapter. The start sequence
## dispatches on `setup`, never on a pose id.
const START_SETUPS := ["bed_stand_up", "standing_place"]

## `asset` is the row's authored pose document; a base chain supplies it to an internal row.
## `driver` is the procedural recipe, `base` an inherited pose id, `delta` an authored asset.
const SPECS := {
	MISSIONARY: {
		"id": MISSIONARY,
		"display_name": "Missionary",
		"family": "bed",
		"frame": "bed",
		"base": "",
		"asset": "poses/missionary_pose.json",
		"delta": "",
		"driver": "poses/missionary_recipe.gd",
		"start": {"setup": "bed_stand_up"},
		"settings_group": "missionary",
		"game_posture": "stand",
		"drive_policy": "missionary",
		"anon": {"mode": "act_body", "profile": "missionary"},
		"contact": {"kind": "opening", "aim": "part", "trims": "missionary"},
		"camera": {"profile": "missionary_shots", "facing": "anon_eye", "eye": "rig"},
		"hands": {"path": "missionary"},
		"controls": {"set": "missionary"},
		"audio": {"impact": "missionary", "speech": "act"},
		"afterglow": {"profile": "passive", "close_window": false},
		"presentation": {
			"profile": "missionary", "hud_label": "Missionary", "tail": "lay",
			"wings": "stock", "kiss": "missionary", "lean": "missionary",
		},
		"scene": {
			"frame": "bed", "requires_bed": true,
			"sources": ["bed_side", "already_lying", "cradle"],
			"stool": false, "standing_free": false,
		},
		"modifiers": {"profile": "missionary"},
		"forms": ["human", "pony"],
		"views": ["desktop"],
		"public": true,
		"offerable": true,
	},
	STANDING: {
		"id": STANDING,
		"display_name": "Standing",
		"family": "standing",
		"frame": "ground",
		"base": "",
		"asset": "poses/standing_pose.json",
		"delta": "",
		"driver": "poses/standing_recipe.gd",
		"start": {"setup": "standing_place"},
		"settings_group": "standing",
		"game_posture": "stand",
		"drive_policy": "standing",
		"anon": {"mode": "player_body", "profile": "standing"},
		"contact": {"kind": "opening", "aim": "part", "trims": "standing"},
		"camera": {"profile": "standing_procedural", "facing": "standing", "eye": "player"},
		"hands": {"path": "standing"},
		"controls": {"set": "standing"},
		"audio": {"impact": "standing", "speech": "act"},
		"afterglow": {"profile": "standing", "close_window": true},
		"presentation": {
			"profile": "standing", "hud_label": "Standing", "tail": "pose",
			"wings": "hold", "kiss": "standing", "lean": "standing",
		},
		"scene": {
			"frame": "ground", "requires_bed": false, "sources": [],
			"stool": true, "standing_free": true,
		},
		"modifiers": {"profile": "standing"},
		"forms": ["human", "pony"],
		"views": ["desktop", "vr"],
		"public": true,
		"offerable": true,
	},
	STANDING_ORAL: {
		"id": STANDING_ORAL,
		"display_name": "Standing oral",
		"family": "standing",
		"frame": "ground",
		"base": STANDING,
		"asset": "",
		"delta": "poses/standing_oral_recipe.gd",
		"driver": "",
		"start": {"setup": "standing_place"},
		"settings_group": "standing",
		"game_posture": "stand",
		"drive_policy": "standing",
		"anon": {"mode": "player_body", "profile": "standing"},
		"contact": {"kind": "mouth", "aim": "part", "trims": "standing"},
		"camera": {"profile": "standing_procedural", "facing": "standing", "eye": "player"},
		"hands": {"path": "oral"},
		"controls": {"set": "standing_oral"},
		"audio": {"impact": "standing", "speech": "oral"},
		"afterglow": {"profile": "passive", "close_window": false},
		"presentation": {
			"profile": "standing_oral", "hud_label": "Oral", "tail": "pose",
			"wings": "hold", "kiss": "standing", "lean": "standing",
		},
		"scene": {
			"frame": "ground", "requires_bed": false, "sources": [],
			"stool": true, "standing_free": true,
		},
		"modifiers": {"profile": "standing"},
		"forms": ["human", "pony"],
		"views": ["desktop", "vr"],
		"public": false,
		"offerable": false,
	},
	BED_FACESIT: {
		"id": BED_FACESIT,
		"display_name": "Face-sit",
		"family": "bed",
		"frame": "bed",
		"base": "",
		"asset": "poses/bed_facesit_pose.json",
		"delta": "",
		"driver": "poses/facesit_recipe.gd",
		"start": {"setup": "bed_stand_up"},
		"settings_group": "missionary",
		"game_posture": "stand",
		"drive_policy": "missionary",
		"anon": {"mode": "act_body", "profile": "facesit"},
		"contact": {"kind": "face", "aim": "part", "trims": "sitting", "follow": false},
		"camera": {"profile": "missionary_shots", "facing": "anon_eye", "eye": "act_body"},
		"hands": {"path": "missionary"},
		"controls": {"set": "facesit"},
		"audio": {"impact": "missionary", "speech": "act"},
		"afterglow": {"profile": "passive", "close_window": false},
		"presentation": {
			"profile": "missionary", "hud_label": "Face-sit", "tail": "pose",
			"wings": "stock", "kiss": "missionary", "lean": "forward_only",
		},
		"scene": {
			"frame": "bed", "requires_bed": true, "sources": [],
			"stool": false, "standing_free": false,
		},
		"modifiers": {"profile": "facesit"},
		"forms": ["human"],
		"views": ["desktop"],
		"public": false,
		"offerable": false,
	},
	COWGIRL: {
		"id": COWGIRL,
		"display_name": "Cowgirl",
		"family": "bed",
		"frame": "bed",
		"base": "",
		"asset": "poses/cowgirl_pose.json",
		"delta": "",
		"driver": "poses/missionary_recipe.gd",
		"start": {"setup": "bed_stand_up"},
		"settings_group": "missionary",
		"game_posture": "stand",
		"drive_policy": "missionary",
		"anon": {"mode": "act_body", "profile": "cowgirl"},
		"contact": {"kind": "opening", "aim": "part", "trims": "cowgirl"},
		"camera": {"profile": "cowgirl_shots", "facing": "anon_eye", "eye": "act_body"},
		"hands": {"path": "standing"},
		"controls": {"set": "cowgirl"},
		"audio": {"impact": "missionary", "speech": "act"},
		"afterglow": {"profile": "passive", "close_window": false},
		"presentation": {
			"profile": "cowgirl", "hud_label": "Cowgirl", "tail": "pose",
			"wings": "stock", "kiss": "missionary", "lean": "forward",
		},
		"scene": {
			"frame": "bed", "requires_bed": true, "sources": ["bed_side", "cradle"],
			"stool": false, "standing_free": false,
		},
		"modifiers": {"profile": "cowgirl"},
		"forms": ["human"],
		"views": ["desktop"],
		"public": false,
		"offerable": false,
	},
}


## The modifier owners each profile installs. A pose change keeps shared owners and swaps the rest;
## the act exit still removes every extra modifier.
const MODIFIER_PROFILES := {
	"missionary": ["prone_sway", "tail_lay"],
	"standing": ["body_sway", "ear_twitch", "tail"],
	"facesit": ["tail"],
	"cowgirl": ["ride_sway", "tail"],
}


## The commands each pose's `controls.set` profile allows. `end` bypasses an edge lock.
const CONTROL_SETS := {
	MISSIONARY: [
		ACT_COMMANDS.THRUST, ACT_COMMANDS.LEAN, ACT_COMMANDS.CARESS, ACT_COMMANDS.KISS,
		ACT_COMMANDS.HOLE, ACT_COMMANDS.END,
	],
	STANDING: [
		ACT_COMMANDS.THRUST, ACT_COMMANDS.LEAN, ACT_COMMANDS.CARESS, ACT_COMMANDS.KISS,
		ACT_COMMANDS.ORAL, ACT_COMMANDS.HOLE, ACT_COMMANDS.END,
	],
	STANDING_ORAL: [ACT_COMMANDS.ORAL, ACT_COMMANDS.END],
	"facesit": [ACT_COMMANDS.THRUST, ACT_COMMANDS.LEAN, ACT_COMMANDS.CARESS,
		ACT_COMMANDS.END],
	COWGIRL: [
		ACT_COMMANDS.THRUST, ACT_COMMANDS.LEAN, ACT_COMMANDS.CARESS, ACT_COMMANDS.KISS,
		ACT_COMMANDS.HOLE, ACT_COMMANDS.END,
	],
}


## The scene block a missing or malformed row reads as. The scene gate fails closed by reading
## `frame` empty and every capability false.
const NO_SCENE := {
	"frame": "", "requires_bed": false, "sources": [],
	"stool": false, "standing_free": false,
}


## The start block a missing or malformed row reads as. An empty setup fails the runtime dispatcher
## closed.
const NO_START := {"setup": ""}


## The shipped spec ids, in table order.
static func ids() -> Array[String]:
	return [MISSIONARY, STANDING, STANDING_ORAL, BED_FACESIT, COWGIRL]


## The raw spec dictionary for `id`, or `{}` when the table has no row.
static func spec(id: String) -> Dictionary:
	return SPECS.get(id, {})


## The scene block for `id`, or the fail-closed default. The returned dictionary is the table's own
## row (or `NO_SCENE`); callers read it and never write it.
static func scene(id: String) -> Dictionary:
	var row: Variant = SPECS.get(id)
	if not row is Dictionary:
		return NO_SCENE
	var block: Variant = (row as Dictionary).get("scene")
	return block if block is Dictionary else NO_SCENE


## The start block for `id`, or the fail-closed default. Callers read it and never write it.
static func start(pose: String) -> Dictionary:
	var row: Variant = SPECS.get(pose)
	if not row is Dictionary:
		return NO_START
	var block: Variant = (row as Dictionary).get("start")
	return block if block is Dictionary else NO_START


## The runtime setup adapter name. An unknown row returns "" and `start()` aborts.
static func start_setup(pose: String) -> String:
	return str(start(pose).get("setup", ""))


## Whether `id` is a public pose. An internal pose is reachable only through its authored edge.
static func is_public(id: String) -> bool:
	var row: Variant = SPECS.get(id)
	return row is Dictionary and bool((row as Dictionary).get("public", false))


## Whether `id` may be offered by the request service. An offerable pose is always public.
static func is_offerable(id: String) -> bool:
	var row: Variant = SPECS.get(id)
	return row is Dictionary and bool((row as Dictionary).get("offerable", false))


## Whether the pose is authored for the player form (`human`/`pony`) and the live view
## (`desktop`/`vr`). A missing row supports nothing.
static func supports(id: String, form: String, view: String) -> bool:
	var row: Variant = SPECS.get(id)
	if not row is Dictionary:
		return false
	var forms_value: Variant = (row as Dictionary).get("forms")
	var views_value: Variant = (row as Dictionary).get("views")
	return forms_value is Array and form in (forms_value as Array) \
		and views_value is Array and view in (views_value as Array)