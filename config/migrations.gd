extends RefCounted
## The player document's version steps, the retired-key erasure and the legacy placement import.
## Every step runs on a detached document and returns it; the caller owns the write.

const DOCUMENT := preload("res://mods/unfplap/config/document.gd")
const DEPRECATIONS := preload("res://mods/unfplap/config/deprecations.gd")
const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")
const PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("config/migrations")

## Keys the mod no longer reads. Erased on every load: the load writes the merged cache back, so
## an ignored key would otherwise persist forever.
const RETIRED_PATHS := [
	"features.act_chat",
	"features.act_text_only_ponese",
	"features.anatomy_align",
	"features.bed_creaks",
	"features.blush_arc",
	"features.body_sway",
	"features.camera_inertia",
	"features.camera_rock",
	"features.cuddle_override",
	"features.dock_tail_follow",
	"features.ear_twitch",
	"features.hold_sway",
	"features.idle_camera_sway",
	"features.lean_return",
	"features.missionary_body_motion",
	"features.pose1_ignore_bed_collision",
	"features.press_y_starts_sex",
	"features.readiness_hud",
	"features.rump_blush",
	"features.settings_tab",
	"features.thrust_camera_rock",
	"features.thrust_tail_dock_jiggle",
	"anatomy.anal_height_mm",
	"anatomy.anal_ring",
	"anatomy.anal_still",
	"anatomy.reseat_tails",
	"anatomy.skeleton_overlay",
	"anatomy.strip_scale",
	"anatomy.strip_width",
	"anatomy.vulva_out_mm",
	"presentation.lean_back_m",
	"presentation.act.climax_mode",
	"presentation.standing.hip_drop_m",
	"presentation.standing.idle_sway_side",
	"presentation.standing.kiss.forelegs",
	"presentation.standing.max_shaft_angle_deg",
	"presentation.standing.rump_follow",
	"presentation.standing.smack.sound",
	"thrust.camera_bob",
	"thrust.camera_motion",
	"auto_thrust.pace_step",
	"anatomy.wink_peak",
]

## Debug rows that became fixed values. They carry no replacement path, so the load erases the
## key itself; `RETIRED_EMPTY_PARENTS` then drops what they leave empty.
const RETIRED_DEBUG_PATHS := [
	"history.apology_repair",
	"history.bad_hurt",
	"history.decay_amount",
	"history.decay_days",
	"history.good_comfort",
	"history.good_repair",
	"history.great_comfort",
	"history.great_repair",
	"history.max_comfort",
	"history.max_hurt",
	"history.mild_hurt",
	"history.offer_block_hurt",
	"history.reminder_hurt",
	"history.severe_hurt",
	"history.withdraw_hurt",
	"history.bad_max",
	"history.early_grace_s",
	"history.good_min",
	"history.min_thrusts",
	"history.p_dislike",
	"history.p_miss",
	"history.p_severe",
	"history.p_silence",
	"history.w_climax",
	"history.w_motion",
	"history.w_not_early",
	"history.w_talk",
	"history.w_touch",
	"history.offer_base_s",
	"history.offer_comfort_scale",
	"history.offer_min_s",
	"history.offer_weight_base",
	"history.offer_weight_comfort",
	"history.offer_weight_hurt",
	"tolerance.decay_amount",
	"tolerance.decay_seconds",
	"tolerance.dislike_amount",
	"tolerance.forgiving_warning",
	"tolerance.like_relief",
	"tolerance.normal_cooldown_s",
	"tolerance.normal_stop",
	"tolerance.normal_warning_1",
	"tolerance.normal_warning_2",
	"tolerance.strict_cooldown_s",
	"tolerance.strict_stop",
	"tolerance.strict_warning",
	"anatomy.wink_min_s",
	"anatomy.wink_max_s",
	"anatomy.heat_rest_open",
	"anatomy.wink_open_min",
	"anatomy.wink_open_max",
	"anatomy.wink_timing",
	"anatomy.fluid_size",
	"anatomy.fluid_y_speed",
	"anatomy.drip",
	"anatomy.fluid_alpha",
	"features.standing_body_sway",
	"features.caress_reach_shoulder_m",
	"caress.contact_smooth",
	"caress.normal_deg_s",
	"presentation.missionary.caress.contact_smooth",
	"presentation.missionary.caress.normal_deg_s",
	"presentation.missionary.part_inset_m",
	"presentation.standing.chest_back_m",
	"thrust.travel",
	"cues.base_stable_seconds",
	"cues.demand_gap_seconds",
	"cues.demand_repeat_seconds",
	"cues.max_age_seconds",
	"cues.override_seconds",
	"cues.override_stable_seconds",
	"cues.overwhelmed_seconds",
	"cues.reaction_max_age_seconds",
	"cues.release_hold_seconds",
	"cues.utterance_gap_seconds",
	"talk.receptive_seconds",
	"talk.talk_cooldown_seconds",
	"talk.touch_cooldown_seconds",
]

## Parents the retired rows leave empty; a block that still has live rows stays.
const RETIRED_EMPTY_PARENTS := [
	"presentation.act",
	"presentation.standing.kiss",
	"presentation.standing.smack",
	"cues",
	"talk",
	"history",
	"tolerance",
]


## Retired settings, then the single structural step. The retired entries run on every file, so a
## retired key can never linger; the version gate keeps the split to one run. A file older than
## that split keeps the keys this build no longer declares: the merge fills those declarations
## from the shipped defaults, and the silent reset of those settings is accepted.
static func migrate(data: Dictionary, version: int) -> Dictionary:
	for rule: DEPRECATIONS.Rule in DEPRECATIONS.rules():
		var value: Variant = DOCUMENT.read_path(data, rule.path, null)
		# A dictionary at a retired leaf is the new nested block that shares its name, not a value
		# to convert; leave it for the declarations that own it.
		if value == null or value is Dictionary:
			continue
		var mapped := rule.apply(value)
		DOCUMENT.erase_path(data, rule.path)
		for key: Variant in mapped.keys():
			DOCUMENT.write_path(data, str(key), mapped[key])
	data = normalize_retired_keys(data)
	if version >= DOCUMENT.SCHEMA_VERSION:
		return data
	return migrate_to_11(data)


## Schema 11: the player's profile moves to the character document and the prompt overrides go.
static func migrate_to_11(data: Dictionary) -> Dictionary:
	DOCUMENT.drop_prompt_overrides(data)
	data = PROFILE.normalize_character_overrides(data)
	return data


## Erase every retired path and drop the sub-blocks it leaves empty.
static func normalize_retired_keys(data: Dictionary) -> Dictionary:
	for path: String in RETIRED_PATHS:
		DOCUMENT.erase_path(data, path)
	for path: String in RETIRED_DEBUG_PATHS:
		DOCUMENT.erase_path(data, path)
	for parent: String in RETIRED_EMPTY_PARENTS:
		var node: Variant = DOCUMENT.read_path(data, parent, null)
		if node is Dictionary and (node as Dictionary).is_empty():
			DOCUMENT.erase_path(data, parent)
	return data


## Move the retired global tail/dock trims and `anatomy.tail_seat.<id>` rows into the one
## anatomy.placement block, then remove the old keys.
static func migrate_tail_seat_placement(data: Dictionary) -> void:
	var anatomy: Variant = data.get("anatomy")
	if not anatomy is Dictionary:
		return
	var block: Dictionary = anatomy
	var has_seats := block.has("tail_seat")
	var has_globals := block.has("tail_offset_mm") or block.has("tail_forward_mm") \
		or block.has("dock_offset_mm")
	if not has_seats and not has_globals:
		return
	var placement: Variant = block.get("placement")
	if not placement is Dictionary:
		placement = {}
	var rows: Dictionary = placement
	var default: Variant = rows.get("default")
	if not default is Dictionary:
		default = {}
	var default_block: Dictionary = default
	if block.has("tail_offset_mm"):
		default_block["tail_y"] = float(block.get("tail_offset_mm", 0.0)) / 1000.0
	if block.has("tail_forward_mm"):
		default_block["tail_z"] = -float(block.get("tail_forward_mm", 0.0)) / 1000.0
	if block.has("dock_offset_mm"):
		default_block["dock_y"] = float(block.get("dock_offset_mm", 0.0)) / 1000.0
	if not default_block.has("dock_scale"):
		default_block["dock_scale"] = 1.0
	rows["default"] = default_block
	var seats: Variant = block.get("tail_seat")
	if seats is Dictionary:
		for id: Variant in (seats as Dictionary).keys():
			var name := str(id)
			if name == "default" or name == "anon":
				continue
			var seat: Variant = (seats as Dictionary)[id]
			if not seat is Dictionary:
				continue
			var over: Variant = rows.get(name)
			if not over is Dictionary:
				over = {}
			var over_block: Dictionary = over
			for pair: Array in [["tail_y", "offset_y", 0.0], ["tail_z", "offset_z", 0.0],
					["dock_y", "dock_y", 0.0], ["dock_scale", "dock_scale", 1.0]]:
				var key := str(pair[0])
				if not over_block.has(key):
					over_block[key] = float(seat.get(str(pair[1]), float(pair[2])))
			rows[name] = over_block
	block["placement"] = rows
	block.erase("tail_seat")
	block.erase("tail_offset_mm")
	block.erase("tail_forward_mm")
	block.erase("dock_offset_mm")
	data["anatomy"] = block


## Move the old anatomy place and anon place rows into the one placement block. A row that already
## equals the resolved default is skipped, so only real overrides survive.
static func normalize_anatomy_placement(data: Dictionary, folder: String,
		default_block: Callable) -> Dictionary:
	migrate_tail_seat_placement(data)
	var mare_path := folder.path_join("anatomy_place.json")
	var anon_path := folder.path_join("anon_place.json")
	var imported_mare := ""
	var imported_anon := ""
	if FileAccess.file_exists(mare_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(mare_path))
		if parsed is Dictionary:
			var legacy := PLACEMENT.migrate_legacy(parsed)
			var base := legacy_placement_default(data, "anatomy.placement.default", default_block)
			for id: Variant in legacy.keys():
				var name := str(id)
				if name == "version":
					continue
				var row: Variant = legacy[id]
				if not row is Dictionary:
					continue
				var expected := PLACEMENT.merge(base,
					SHIPPED_DATA.characters_block("anatomy.placement." + name))
				var values := PLACEMENT.row_to_placement(row)
				var over := PLACEMENT.diff(PLACEMENT.sanitize(values, expected), expected)
				if over.is_empty():
					continue
				var existing: Variant = DOCUMENT.read_path(data, "anatomy.placement." + name, {})
				var merged := PLACEMENT.merge(expected, over)
				merged = PLACEMENT.merge(merged, existing)
				var final_over := PLACEMENT.diff(merged, expected)
				if not final_over.is_empty():
					DOCUMENT.write_path(data, "anatomy.placement." + name, final_over)
			imported_mare = mare_path
	if FileAccess.file_exists(anon_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(anon_path))
		if parsed is Dictionary:
			var base := legacy_placement_default(data, "anatomy.placement.anon", default_block)
			var values := PLACEMENT.row_to_placement(parsed)
			var over := PLACEMENT.diff(PLACEMENT.sanitize(values, base), base)
			if not over.is_empty():
				var existing: Variant = DOCUMENT.read_path(data, "anatomy.placement.anon", {})
				var merged := PLACEMENT.merge(base, over)
				merged = PLACEMENT.merge(merged, existing)
				var final_over := PLACEMENT.diff(merged, base)
				if not final_over.is_empty():
					DOCUMENT.write_path(data, "anatomy.placement.anon", final_over)
			imported_anon = anon_path
	# The player part has no X or pitch offset; drop keys an older save carried.
	var anon: Variant = DOCUMENT.read_path(data, "anatomy.placement.anon", null)
	if anon is Dictionary:
		(anon as Dictionary).erase("offset_x")
		(anon as Dictionary).erase("pitch_deg")
	return {"data": data, "mare_path": imported_mare, "anon_path": imported_anon}


static func legacy_placement_default(data: Dictionary, path: String,
		default_block: Callable) -> Dictionary:
	var base: Dictionary = default_block.call(path + ".")
	var raw: Variant = DOCUMENT.read_path(data, path, null)
	if raw is Dictionary:
		base = PLACEMENT.merge(base, raw)
	return base


static func archive(path: String) -> void:
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var target := path + ".migrated"
	var index := 1
	while FileAccess.file_exists(target):
		index += 1
		target = "%s.migrated%d" % [path, index]
	var source_global := ProjectSettings.globalize_path(path)
	var target_global := ProjectSettings.globalize_path(target)
	if DirAccess.rename_absolute(source_global, target_global) != OK:
		L.warning("could not archive %s", [path])
		return
