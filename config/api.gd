extends RefCounted
## Scope: process
## Holds the shipped and player documents, the merged cast and the settings page for the process.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const CATALOG := preload("res://mods/unfplap/config/catalog.gd")
const DOCUMENT := preload("res://mods/unfplap/config/document.gd")
const MIGRATIONS := preload("res://mods/unfplap/config/migrations.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const FILE_IO := preload("res://mods/unfplap/config/file.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const DEFAULTS := preload("res://mods/unfplap/shared/defaults_data.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")
const GAME := preload("res://mods/unfplap/config/game.gd")
const UI := preload("res://mods/unfplap/config/ui/page.gd")
## Cross-mod provider layers, merged over the shipped roster.
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")

## The one instance every consumer reads by preload: `preload(".../config/api.gd").CFG`.
static var CFG := new()

const ID := "unfplap"
const FILE := "settings.json"
## The player's character file: the profile difference and the per-mare rows.
const CHARACTERS_FILE := "characters.json"
## The ten declared default-placement declarations, keyed by their block key.
const PLACEMENT_KEYS: Array[String] = ["offset_x", "offset_y", "offset_z", "pitch_deg", "scale",
	"tail_y", "tail_z", "dock_y", "dock_scale", "tail_tilt_deg"]

# ---------------------------------------------------------------- global settings
# One field per declaration, here and in `config/catalog/`. A field is read-only by contract:
# only the funnel assigns it, so no caller needs a setter.
var act_key: float = 0.0
var act_controls: bool = false
var hud_readouts: bool = false
var captions_on_top: bool = false
var mute_ponese_audio: bool = false
var pack_smack_sound: bool = false
var max_pony_climaxes: float = 0.0
var pixels_per_cm: float = 0.0
var orientation: String = ""
var standing_stool: bool = false
var act_input_shield: bool = false
var debug_mode: bool = false
var max_depth: float = 0.0
var min_depth: float = 0.0
var pace: float = 0.0
var curve: String = ""
var debug_perf: bool = false
var climax_mode: String = ""
var blush_arc: bool = false
var face_debug: bool = false
var travel: float = 0.0
var path_id: String = ""
var caress_debug: bool = false
var caress_reach_shoulder_m: float = 0.0
var hover_m: float = 0.0
var ignore: Array[String]
var normal_deg_s: float = 0.0
var contact_smooth: float = 0.0
var oval_across_m: float = 0.0
var oval_up_m: float = 0.0
var canon: float = 0.0
var hoers: float = 0.0
var mounting: float = 0.0
var same_height: float = 0.0
var bob: float = 0.0
var surge: float = 0.0
var idle_camera_sway: bool = false
var base_stable_seconds: float = 0.0
var demand_gap_seconds: float = 0.0
var demand_repeat_seconds: float = 0.0
var max_age_seconds: float = 0.0
var override_seconds: float = 0.0
var override_stable_seconds: float = 0.0
var overwhelmed_seconds: float = 0.0
var reaction_max_age_seconds: float = 0.0
var release_hold_seconds: float = 0.0
var utterance_gap_seconds: float = 0.0
var receptive_seconds: float = 0.0
var talk_cooldown_seconds: float = 0.0
var touch_cooldown_seconds: float = 0.0
var anatomy_oral: bool = false
var anatomy_holes: bool = false
var missionary_body_motion: bool = false
var anon_size_match: float = 0.0
var disable_fold_coloring: bool = false
var free_look: bool = false
var part_inset_m: float = 0.0
var size_group: String = ""
var vulva_shift_mm_canon: float = 0.0
var vulva_shift_mm_mounting: float = 0.0
var vulva_shift_mm_same_height: float = 0.0
var vulva_shift_mm_hoers: float = 0.0
var vulva_pitch_deg_canon: float = 0.0
var vulva_pitch_deg_mounting: float = 0.0
var vulva_pitch_deg_same_height: float = 0.0
var vulva_pitch_deg_hoers: float = 0.0
var vulva_depth_shift_mm_canon: float = 0.0
var vulva_depth_shift_mm_mounting: float = 0.0
var vulva_depth_shift_mm_same_height: float = 0.0
var vulva_depth_shift_mm_hoers: float = 0.0
var missionary_vulva_hug_mm_canon: float = 0.0
var missionary_vulva_hug_mm_mounting: float = 0.0
var missionary_vulva_hug_mm_same_height: float = 0.0
var missionary_vulva_hug_mm_hoers: float = 0.0
var head_clearance_mm_canon: float = 0.0
var head_clearance_mm_mounting: float = 0.0
var head_clearance_mm_same_height: float = 0.0
var head_clearance_mm_hoers: float = 0.0
var gaze_offset_mm_canon: float = 0.0
var gaze_offset_mm_mounting: float = 0.0
var gaze_offset_mm_same_height: float = 0.0
var gaze_offset_mm_hoers: float = 0.0
var chin_up_deg: float = 0.0
var neck_down_deg: float = 0.0
var tail_pitch_deg: float = 0.0
var yaw_deg: float = 0.0
var standing_body_sway: bool = false
var thrust_ear_twitch: bool = false
var camera_forward_m: float = 0.0
var camera_pitch_deg: float = 0.0
var chest_back_m: float = 0.0
var gap_offset_m: float = 0.0
var stool_gap_m: float = 0.0
var stool_height_m: float = 0.0
var glance_back_speed: float = 0.0
var hip_drop_m: float = 0.0
var torso_angle_deg: float = 0.0
var camera_yaw_deg: float = 0.0
var lean_drop: float = 0.0
var lean_forward: float = 0.0
var lean_side: float = 0.0
var mouth_drop: float = 0.0
var mouth_forward: float = 0.0
var mouth_right: float = 0.0
var arc_m: float = 0.0
var height_m: float = 0.0
var hind_m: float = 0.0
var smack_pitch_deg: float = 0.0
var raise_m: float = 0.0
var raise_speed: float = 0.0
var return_speed: float = 0.0
var center_back_m: float = 0.0
var center_height_m: float = 0.0
var intensity: float = 0.0
var radius: float = 0.0
var smack_intensity: float = 0.0
var anatomy_mode: String = ""
var dock_style: String = ""
var skin_strip: bool = false
var teats: bool = false
var anatomy_fluid: bool = false
var vulva_height: float = 0.0
var anal_scale: float = 0.0
var skin_tone: float = 0.0
var vulva_inner_color: Color
var clitoris_color: Color
var body_coat_deform: bool = false
var edit_target: String = ""
var offset_x: float = 0.0
var offset_y: float = 0.0
var offset_z: float = 0.0
var pitch_deg: float = 0.0
var scale: float = 0.0
var tail_y: float = 0.0
var tail_z: float = 0.0
var dock_y: float = 0.0
var dock_scale: float = 0.0
var tail_tilt_deg: float = 0.0
var anon_offset_y: float = 0.0
var anon_offset_z: float = 0.0
var anon_scale: float = 0.0
var player_scale: float = 0.0
var part_length_scale: float = 0.0
var part_base_scale: float = 0.0
var part_mid_scale: float = 0.0
var part_head_scale: float = 0.0
var part_throb: float = 0.0
var part_front_m: float = 0.0
var pelvis_gap_m: float = 0.0
var debug_aim_points: bool = false
var debug_hide_tails: bool = false
var vulva_hug_mm: float = 0.0
var anal_hug_mm: float = 0.0
var anal_aim_mm: float = 0.0
var anal_body_depth_mm: float = 0.0
var lip_vertical: float = 0.0
var coat_spread: float = 0.0
var coat_hole: float = 0.0
var coat_hole_height: float = 0.0
var coat_hole_depth_mm: float = 0.0
var jiggle_still: float = 0.0
var still_oval: float = 0.0
var still_fade: float = 0.0
var still_height_mm: float = 0.0
var draw_still_zones: bool = false
var skeleton_overlay: bool = false
var coat_line: bool = false
var draw_coat_line: bool = false
var wink_min_s: float = 0.0
var wink_max_s: float = 0.0
var heat_rest_open: float = 0.0
var wink_open_min: float = 0.0
var wink_open_max: float = 0.0
var wink_timing: float = 0.0
var fluid_size: float = 0.0
var fluid_y_speed: float = 0.0
var drip: float = 0.0
var fluid_alpha: float = 0.0
var promiscuity: String = ""
var estrus_cycle: bool = false
var act_speech_feel: bool = false
var apology_repair: float = 0.0
var bad_hurt: float = 0.0
var decay_amount: float = 0.0
var decay_days: float = 0.0
var good_comfort: float = 0.0
var good_repair: float = 0.0
var great_comfort: float = 0.0
var great_repair: float = 0.0
var max_comfort: float = 0.0
var max_hurt: float = 0.0
var mild_hurt: float = 0.0
var offer_block_hurt: float = 0.0
var reminder_hurt: float = 0.0
var severe_hurt: float = 0.0
var withdraw_hurt: float = 0.0
var bad_max: float = 0.0
var early_grace_s: float = 0.0
var good_min: float = 0.0
var min_thrusts: float = 0.0
var p_dislike: float = 0.0
var p_miss: float = 0.0
var p_severe: float = 0.0
var p_silence: float = 0.0
var w_climax: float = 0.0
var w_motion: float = 0.0
var w_not_early: float = 0.0
var w_talk: float = 0.0
var w_touch: float = 0.0
var offer_base_s: float = 0.0
var offer_comfort_scale: float = 0.0
var offer_min_s: float = 0.0
var offer_weight_base: float = 0.0
var offer_weight_comfort: float = 0.0
var offer_weight_hurt: float = 0.0
var tolerance_decay_amount: float = 0.0
var decay_seconds: float = 0.0
var dislike_amount: float = 0.0
var forgiving_warning: float = 0.0
var like_relief: float = 0.0
var normal_cooldown_s: float = 0.0
var normal_stop: float = 0.0
var normal_warning_1: float = 0.0
var normal_warning_2: float = 0.0
var strict_cooldown_s: float = 0.0
var strict_stop: float = 0.0
var strict_warning: float = 0.0
var kissing_reactions: bool = false
var pantyhose_undress: bool = false
var pantyhose_bulge: bool = false
var pantyhose_jiggle: bool = false
var pantyhose_hull_width: float = 0.0
var pantyhose_hull_height: float = 0.0
var pantyhose_hull_smoothing: float = 0.0
var pantyhose_hull_margin_mm: float = 0.0
var pantyhose_hull_min_margin_mm: float = 0.0
var pantyhose_hull_show: bool = false


# ---------------------------------------------------------------- game mirrors
## The game's pony-size preset; `canon` outside a live settings node.
var pony_size := "canon"
## The game's speech-text mode: the explicit bottom caption, overhead or automatic.
var caption_mode := ""
## The game's Anon height scale; the ordinary 1.0 outside a live settings node.
var anon_height_scale := 1.0
## The game's Ponese TTS switch.
var tts_enabled := false
## The provider layer era; the eligibility service's cache key. Read live from the layer store.
var provider_revision: int:
	get:
		return PROVIDERS.revision
## Bumped on every load and every write; a cached read compares it.
var generation := 0
## Bumped whenever the placement view can have changed; the anatomy controller re-reads on it.
var placement_revision := 0

## The shared change signal, aliased so a consumer connects to `C.updated`.
var updated: Signal = CHANGE.updated

## The final merged cast: base cast, provider ids, player override ids and live adult mares. It
## holds the one `default` entry and never `anon`.
var chars: Dictionary[String, TYPES.CharacterConfiguration]:
	get:
		_ensure_chars()
		return _chars

## The declaration of every setting, by name, and the same declarations in page order.
var _decls: Dictionary = {}
var _decl_order: Array[TYPES.Declaration] = []
## The merged player view, parsed, migrated and written back on the first call.
var _cache: Dictionary = {}
var _loaded := false
var _shipped_valid := true
var _shipped_error := ""
var _shipped_problems := 0
var _game_settings: Node = null
var _game_change := Callable()
## The merged cast, built lazily and refreshed in place; `default` is the one global entry.
var _chars: Dictionary[String, TYPES.CharacterConfiguration] = {}
var _chars_generation := -1
var _chars_revision := -1
var _char_stamp: Dictionary = {}


func _init() -> void:
	_decl_order = CATALOG.build()
	for d: TYPES.Declaration in _decl_order:
		if _decls.has(d.name):
			LOG.error("config: duplicate declaration %s", [d.name])
		_decls[d.name] = d
		d.default = _shipped_value(d.path)
		if d.default != null and not _shipped_type_ok(d, d.default):
			_shipped_fail("wrong shipped default type for %s" % d.path)
			d.default = null
		# A weak handle, so the catalogue never keeps the service alive through a cycle.
		d._owner = weakref(self)
	_assert_parity()
	_apply_values_from(DEFAULTS.document())


# ---------------------------------------------------------------- lifecycle
## The boot load: read both player files, migrate, merge, write the pair back, refresh the game
## mirrors and the fields, then hook the game signal. False means the shipped document is invalid.
func load() -> bool:
	if not _loaded:
		_load()
	return _shipped_valid


## Bind the game's settings page; the page reads the declarations and writes through the funnel.
func bind_page(page: Node, debug_builder: Callable) -> void:
	_reload()
	UI.inject(page, _ui_context(debug_builder))


## The process teardown: clear the injected pages, drop the game signal and the provider layers.
func shutdown() -> void:
	UI.clear_pages()
	_unhook_game()
	reset_providers()


## Reload the player file now; the page calls this when it opens, so a hand edit applies without a
## restart. Not named `reload`, which `Script` already defines.
func _reload() -> void:
	_loaded = false
	self.load()


# ---------------------------------------------------------------- the write funnel
## The one write funnel: sanitise, assign the field, persist the value and notify.
func _store(d: TYPES.Declaration, value: Variant) -> void:
	var clean: Variant = _field_value(d, value)
	var data := _draft()
	DOCUMENT.write_path(data, d.path, _json_value(d, clean))
	_commit(data)


## The test-only write by name; a name with no declaration is ignored.
func _set_value(name: String, value: Variant) -> void:
	var d: TYPES.Declaration = _decls.get(name)
	if d != null:
		_store(d, value)


## The declaration-backed write a declaration's own setter calls; resolved by name so a
## declaration never captures itself.
func _store_by_name(name: String, value: Variant) -> void:
	var d: TYPES.Declaration = _decls.get(name)
	if d != null:
		_store(d, value)


## The debug placement-target pill's one action.
func select_placement_target(value: String) -> void:
	_set_value("edit_target", value)


## The act's live shape control keeps the waveform the player last chose.
func set_auto_shape(value: String) -> void:
	_set_value("curve", value)


## The declaration behind a name; the tests read its bounds and shipped value from here.
func _decl(name: String) -> TYPES.Declaration:
	return _decls.get(name) as TYPES.Declaration


## A settings edit: write the document, then the one change pass.
func _commit(data: Dictionary) -> void:
	_write(data)
	CHANGE.notify()


func _notify() -> void:
	CHANGE.notify()


func _write(data: Dictionary) -> void:
	_cache = data
	generation += 1
	placement_revision += 1
	_apply_values_from(_cache)
	if not _write_files(_cache):
		LOG.error("config: the new value is live in memory but was not saved")


## Assign every field from a document. The stored value is sanitised once here, so a field read is
## always in its declared bounds and a hot consumer never clamps.
func _apply_values_from(data: Dictionary) -> void:
	for d: TYPES.Declaration in _decl_order:
		var raw: Variant = DOCUMENT.read_path(data, d.path, d.default)
		set(d.name, _field_value(d, raw))


## The typed field value for one raw stored value.
func _field_value(d: TYPES.Declaration, value: Variant) -> Variant:
	match d.kind:
		TYPES.KIND_FLAG:
			return bool(value)
		TYPES.KIND_NUM:
			var number := float(value) if value is float or value is int else float(d.default)
			if not is_finite(number):
				return d.default
			return number if d.debug else clampf(number, d.low, d.high)
		TYPES.KIND_CHOICE:
			var text := str(value)
			return text if d.options.has(text) else d.default
		TYPES.KIND_LIST:
			var out: Array[String] = []
			if value is Array:
				for raw: Variant in value:
					var name := str(raw).to_lower()
					if d.options.has(name) and not out.has(name):
						out.append(name)
			return out
		TYPES.KIND_COLOR:
			if value is Color:
				return value
			return Color.from_string(str(value), Color.from_string(str(d.default), Color.WHITE))
	return value


## The JSON value a field value is stored as.
func _json_value(d: TYPES.Declaration, value: Variant) -> Variant:
	if d.kind == TYPES.KIND_COLOR:
		return (value as Color).to_html()
	return value


## Every declared field has a declaration and every declaration has a field.
func _assert_parity() -> void:
	var excluded := ["pony_size", "caption_mode", "anon_height_scale", "tts_enabled",
		"provider_revision", "generation", "placement_revision", "chars", "updated"]
	var fields: Dictionary = {}
	for row: Dictionary in get_property_list():
		if int(row.get("usage", 0)) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var name := str(row.get("name", ""))
		if name.begins_with("_") or name in excluded:
			continue
		fields[name] = true
	for name: String in fields:
		if not _decls.has(name):
			LOG.error("config: field %s has no declaration", [name])
	for d: TYPES.Declaration in _decl_order:
		if not fields.has(d.name):
			LOG.error("config: declaration %s has no field", [d.name])


# ---------------------------------------------------------------- section state
## A section's open state, remembered in the user settings under `ui.sections`. The Debug block
## starts collapsed; every other section starts open.
func section_open(tab: String, group: String) -> bool:
	var ui: Variant = _read().get("ui")
	var sections: Variant = (ui as Dictionary).get("sections") if ui is Dictionary else null
	if not sections is Dictionary:
		return group != "Debug"
	return bool((sections as Dictionary).get(tab + "/" + group, group != "Debug"))


func set_section_open(tab: String, group: String, open: bool) -> void:
	var data := _draft()
	var ui: Variant = data.get("ui")
	if not ui is Dictionary:
		ui = {}
	var sections: Variant = (ui as Dictionary).get("sections")
	if not sections is Dictionary:
		sections = {}
	(ui as Dictionary)["sections"] = sections
	(sections as Dictionary)[tab + "/" + group] = open
	data["ui"] = ui
	_write(data)


# ---------------------------------------------------------------- game mirrors
func _hook_game() -> void:
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null or loop.root == null:
		return
	var settings := GAME.settings_node(loop.root)
	if not is_instance_valid(settings):
		return
	_game_settings = settings
	if settings.has_signal("changed"):
		if not _game_change.is_valid():
			# A weak handle, so the game's own signal never keeps the process service alive past
			# the tree's teardown.
			var owner: WeakRef = weakref(self)
			_game_change = func(_key: String) -> void:
				var service: Variant = owner.get_ref()
				if service != null:
					service._refresh_game()
		if not settings.is_connected("changed", _game_change):
			settings.changed.connect(_game_change)
	_refresh_game()


func _unhook_game() -> void:
	if is_instance_valid(_game_settings) and _game_change.is_valid() \
			and _game_settings.is_connected("changed", _game_change):
		_game_settings.changed.disconnect(_game_change)
	_game_settings = null


## Re-read the four game values and emit the same `updated` a settings edit emits.
func _refresh_game() -> void:
	if not is_instance_valid(_game_settings):
		pony_size = "canon"
		caption_mode = ""
		anon_height_scale = 1.0
		tts_enabled = false
		CHANGE.notify()
		return
	pony_size = GAME.setting_string(_game_settings, "ponies/size")
	caption_mode = GAME.setting_string(_game_settings, "access/speech_text")
	anon_height_scale = GAME.anon_height_scale(_game_settings)
	tts_enabled = GAME.tts_enabled(_game_settings)
	CHANGE.notify()


# ---------------------------------------------------------------- queries
## The display label of one automatic-stroke shape; the HUD needs the shipped words, not the id.
func auto_shape_label(value: String) -> String:
	var d: TYPES.Declaration = _decls.get("curve")
	if d == null:
		return value
	var index := d.options.find(value)
	if index >= 0 and index < d.labels.size():
		return str(d.labels[index])
	return value


func vulva_shift_mm_for(size: String) -> float:
	match size:
		"mounting": return vulva_shift_mm_mounting
		"same height": return vulva_shift_mm_same_height
		"hoers": return vulva_shift_mm_hoers
	return vulva_shift_mm_canon


func vulva_pitch_deg_for(size: String) -> float:
	match size:
		"mounting": return vulva_pitch_deg_mounting
		"same height": return vulva_pitch_deg_same_height
		"hoers": return vulva_pitch_deg_hoers
	return vulva_pitch_deg_canon


func vulva_depth_shift_mm_for(size: String) -> float:
	match size:
		"mounting": return vulva_depth_shift_mm_mounting
		"same height": return vulva_depth_shift_mm_same_height
		"hoers": return vulva_depth_shift_mm_hoers
	return vulva_depth_shift_mm_canon


func vulva_hug_mm_for(size: String) -> float:
	match size:
		"mounting": return missionary_vulva_hug_mm_mounting
		"same height": return missionary_vulva_hug_mm_same_height
		"hoers": return missionary_vulva_hug_mm_hoers
	return missionary_vulva_hug_mm_canon


func head_clearance_mm_for(size: String) -> float:
	match size:
		"mounting": return head_clearance_mm_mounting
		"same height": return head_clearance_mm_same_height
		"hoers": return head_clearance_mm_hoers
	return head_clearance_mm_canon


func gaze_offset_mm_for(size: String) -> float:
	match size:
		"mounting": return gaze_offset_mm_mounting
		"same height": return gaze_offset_mm_same_height
		"hoers": return gaze_offset_mm_hoers
	return gaze_offset_mm_canon


## The caress palm scale for one pony-size preset. Typed: the camera reads it every tick.
func palm_scale_for(size: String) -> float:
	match size:
		"canon": return canon
		"mounting": return mounting
		"same height": return same_height
		"hoers": return hoers
	return 1.0


# ---------------------------------------------------------------- the merged view
## The merged settings view, detached from the live cache. Public callers (the tools, the suites)
## own the copy; the mod's internal readers use the shared view.
func data() -> TYPES.Block:
	return TYPES.Block.of(_draft())


## The shipped settings document, the global profile and the code-owned section state. Detached,
## and empty when a shipped document is invalid.
func defaults() -> TYPES.Block:
	var base := _defaults()
	if base.is_empty():
		return TYPES.Block.of({})
	return TYPES.Block.of(base.duplicate(true))


func _read() -> Dictionary:
	if not _loaded:
		_load()
	return _cache


func _draft() -> Dictionary:
	if not _loaded:
		_load()
	return _cache.duplicate(true)


## Player values merge over the shipped defaults, and every declaration is materialised in the
## player file on first run. A changed shipped default therefore never reaches an existing player:
## their saved value keeps winning, and moving that value into the shipped document is a migration.
func _load() -> void:
	_loaded = true
	generation += 1
	var base := _defaults()
	# A missing or malformed shipped document is a shipped-data error: never read, migrate or
	# write a partial profile on top of it.
	if base.is_empty():
		_cache = {}
		return
	var path := _path()
	var characters_path := _characters_path()
	var stored := _read_player_file(path)
	var stored_characters := _read_player_file(characters_path)
	var data: Dictionary = stored["data"]
	var characters: Dictionary = stored_characters["data"]
	var moved := DOCUMENT.import_player(data, characters, bool(stored_characters["present"]))
	if bool(moved["split"]):
		characters = PROFILE.normalize_character_overrides(characters)
	if bool(moved["recovered"]):
		LOG.warning("config: kept the character data in %s and erased it from %s", [
			characters_path, path])
	var before := DOCUMENT.attach_characters(data.duplicate(true), characters)
	data = DOCUMENT.attach_characters(data, characters)
	var file_version := int(stored["version"])
	data = MIGRATIONS.migrate(data, file_version)
	# A current file still imports a legacy placement file that appeared after the schema bump
	# (for example a copied profile); the files are archived after the write below.
	var legacy := MIGRATIONS.normalize_anatomy_placement(data, path.get_base_dir(),
		Callable(self, "_default_block"))
	data = legacy["data"]
	_log_migration(path, before, data, file_version)
	data = DOCUMENT.merge(base, data)
	data["version"] = DOCUMENT.SCHEMA_VERSION
	_cache = data
	placement_revision += 1
	_apply_values_from(data)
	_hook_game()
	if _write_files(data):
		MIGRATIONS.archive(str(legacy["mare_path"]))
		MIGRATIONS.archive(str(legacy["anon_path"]))


## Read one player document, preserving an unusable one so the fresh write cannot destroy it.
func _read_player_file(path: String) -> Dictionary:
	var out := FILE_IO.read(path, DOCUMENT.SCHEMA_VERSION)
	var problem := str(out["problem"])
	if not problem.is_empty():
		var backup := FILE_IO.preserve(path)
		LOG.error("config: %s %s; preserved as %s and starting from defaults", [
			path, problem, backup if not backup.is_empty() else "(could not preserve)"])
	return out


## Write both player files; the pair is not atomic. An empty character document removes its file.
func _write_files(data: Dictionary) -> bool:
	var ok := FILE_IO.write(_path(), DOCUMENT.settings_document(data))
	var characters := DOCUMENT.characters_document(data)
	var path := _characters_path()
	if characters.is_empty():
		if not FILE_IO.remove(path):
			LOG.error("config: could not remove the stale %s", [path])
			ok = false
	elif not FILE_IO.write(path, characters):
		ok = false
	return ok


func _path() -> String:
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		var mods := GAME.mods_node(loop.root)
		var folder := GAME.mods_data_folder(mods, ID)
		if not folder.is_empty():
			return folder.path_join(FILE)
	return "user://mods/data/%s/%s" % [ID, FILE]


## The player's character document sits beside the settings document.
func _characters_path() -> String:
	return _path().get_base_dir().path_join(CHARACTERS_FILE)


## The default block under a dotted prefix. Private to the placement migration.
func _default_block(prefix: String) -> Dictionary:
	var out: Dictionary = {}
	for d: TYPES.Declaration in _decl_order:
		if d.path.begins_with(prefix):
			DOCUMENT.write_path(out, d.path.substr(prefix.length()), d.default)
	return out


## Report a migration only when it actually changed the player document. The merge below adds the
## defaults, which is not a migration, so the diff runs on the migrated player data alone.
func _log_migration(path: String, before: Dictionary, after: Dictionary,
		file_version: int) -> void:
	var schema_changed := file_version != DOCUMENT.SCHEMA_VERSION
	var diff := DOCUMENT.migration_diff(before, after)
	var changed: Array = diff["changed"]
	var added: Array = diff["added"]
	var removed: Array = diff["removed"]
	var total := changed.size() + added.size() + removed.size()
	# A fresh profile has no player data to migrate; the empty `anatomy` block the structural
	# chain creates is not a migration.
	if before.is_empty():
		return
	if not schema_changed and total == 0:
		return
	if schema_changed:
		LOG.warning("config: migrated %s (schema %d -> %d)", [
			path, file_version, DOCUMENT.SCHEMA_VERSION])
	if total == 0:
		return
	var rows: Array = []
	for key: Variant in changed:
		rows.append("changed %s: %s -> %s" % [str(key), _short_leaf(before, str(key)),
			_short_leaf(after, str(key))])
	for key: Variant in added:
		rows.append("added %s: %s" % [str(key), _short_leaf(after, str(key))])
	for key: Variant in removed:
		rows.append("removed %s: %s" % [str(key), _short_leaf(before, str(key))])
	var lines := PackedStringArray()
	for index: int in mini(rows.size(), 12):
		lines.append("\t" + str(rows[index]))
	if rows.size() > 12:
		lines.append("\t… %d more" % (rows.size() - 12))
	LOG.warning("config: %d migration change%s (%d changed, %d added, %d removed)\n%s", [
		total, "" if total == 1 else "s", changed.size(), added.size(), removed.size(),
		"\n".join(lines)])


## One leaf value read back out of a document for the migration log.
func _short_leaf(data: Dictionary, path: String) -> String:
	var value: Variant = DOCUMENT.read_path(data, path, null)
	if value == null:
		return "null"
	var text := JSON.stringify(value)
	return text if text.length() <= 80 else text.substr(0, 79) + "…"


## The shipped defaults document, parsed once by the defaults data module. Empty, plus one logged
## error per problem, when the file is missing or malformed; whether it is usable is tracked apart.
func _shipped() -> Dictionary:
	var document := DEFAULTS.document()
	if not DEFAULTS.valid():
		_shipped_fail(DEFAULTS.error())
	return document


func _shipped_value(path: String) -> Variant:
	var document := _shipped()
	if not DEFAULTS.valid():
		return null
	var node: Variant = document
	for part: String in path.split(".", false):
		if not node is Dictionary or not (node as Dictionary).has(part):
			_shipped_fail("no shipped default for %s" % path)
			return null
		node = (node as Dictionary)[part]
	return node


## The shipped characters document, parsed once by the defaults data module: the global profile,
## the character templates and the placement rows. It never reaches the player file.
func _characters() -> Dictionary:
	var document := DEFAULTS.characters()
	if not DEFAULTS.characters_valid():
		_shipped_fail(DEFAULTS.characters_error())
	return document


## The JSON value must match the declaration kind. The schema test checks the same rules; this
## keeps a hand-edited or stale document from silently coercing at run time.
func _shipped_type_ok(d: TYPES.Declaration, value: Variant) -> bool:
	match d.kind:
		TYPES.KIND_FLAG:
			return value is bool
		TYPES.KIND_NUM:
			return value is int or value is float
		TYPES.KIND_CHOICE:
			return value is String and d.options.has(value)
		TYPES.KIND_LIST:
			if not value is Array:
				return false
			for item: Variant in value:
				if not item is String or not d.options.has(item):
					return false
			return true
		TYPES.KIND_COLOR:
			return value is String and _is_hex_color(str(value))
	return false


func _is_hex_color(value: String) -> bool:
	var re := RegEx.new()
	re.compile("^[0-9a-f]{6}([0-9a-f]{2})?$")
	return re.search(value.strip_edges().lstrip("#").to_lower()) != null


func _shipped_fail(message: String) -> void:
	_shipped_problems += 1
	_shipped_valid = false
	if _shipped_error.is_empty():
		_shipped_error = message
	if _shipped_problems <= 8:
		LOG.error("config: %s", [message])
	elif _shipped_problems == 9:
		LOG.error("config: further shipped-default problems suppressed")


## The one block that is code rather than shipped data: the section state.
func _code_defaults() -> Dictionary:
	# Built-in character templates are not materialized here: the profile merge seeds them, and
	# the saved `characters` block holds only the player's real differences. That is what lets a
	# provider pack update a default mare without overwriting a player's edits.
	return {"ui": {"sections": {}}}


func _defaults() -> Dictionary:
	var shipped := _shipped()
	# The characters document is content, not settings, but the mod cannot resolve a mare without
	# it; its global profile joins the merged view so a fresh profile reads one document.
	_characters()
	if not _shipped_valid:
		return {}
	return DOCUMENT.merge(DOCUMENT.merge(_code_defaults(), shipped),
		{"default": DEFAULTS.characters_block("default")})


# ---------------------------------------------------------------- the merged cast
## The complete record for any id. A known id returns the shared entry; an unknown one gets a fresh
## record and is not added to the cast.
func char(id: String) -> TYPES.CharacterConfiguration:
	var existing: Variant = _chars.get(id)
	if existing is TYPES.CharacterConfiguration:
		var c := existing as TYPES.CharacterConfiguration
		if int(_char_stamp.get(id, -1)) != _stamp():
			PROFILE.refresh_character(c, _read(), generation, PROVIDERS.revision, true)
			_char_stamp[id] = _stamp()
		return c
	return PROFILE.build_character(id, _read(), generation, PROVIDERS.revision,
		_placement_for(id), PROFILE.is_known(id))


## Add or refresh a live adult mare in the merged cast, then notify.
func track(id: String) -> void:
	if id.is_empty() or id == "anon" or id == "default":
		return
	var existing: Variant = _chars.get(id)
	if existing is TYPES.CharacterConfiguration:
		PROFILE.refresh_character(existing as TYPES.CharacterConfiguration, _read(), generation,
			PROVIDERS.revision, true)
	else:
		_chars[id] = PROFILE.build_character(id, _read(), generation, PROVIDERS.revision,
			_placement_for(id), true)
	_char_stamp[id] = _stamp()
	CHANGE.notify()


func _stamp() -> int:
	return generation * 1000003 + PROVIDERS.revision


func _ensure_chars() -> void:
	if _chars_generation == generation and _chars_revision == PROVIDERS.revision:
		return
	_rebuild_chars()
	_chars_generation = generation
	_chars_revision = PROVIDERS.revision


## Base cast first, then provider ids, player override ids and the live mares already tracked.
## Every held record is refreshed in place, so a caller that kept one sees the new values.
func _rebuild_chars() -> void:
	var ids: Array[String] = ["default"]
	for id: String in PROFILE.character_order():
		if not ids.has(id):
			ids.append(id)
	for id: String in PROVIDERS.ids():
		if not ids.has(id):
			ids.append(id)
	var roster: Variant = _read().get("characters", {})
	if roster is Dictionary:
		for key: Variant in (roster as Dictionary).keys():
			var id := str(key)
			if not ids.has(id):
				ids.append(id)
	for id: String in _chars.keys():
		if not ids.has(id):
			ids.append(id)
	var next: Dictionary[String, TYPES.CharacterConfiguration] = {}
	for id: String in ids:
		var existing: Variant = _chars.get(id)
		if existing is TYPES.CharacterConfiguration:
			PROFILE.refresh_character(existing as TYPES.CharacterConfiguration, _read(),
				generation, PROVIDERS.revision, true)
			next[id] = existing
		else:
			next[id] = PROFILE.build_character(id, _read(), generation,
				PROVIDERS.revision, _placement_for(id), PROFILE.is_known(id))
		_char_stamp[id] = _stamp()
	_chars = next


func _placement_for(id: String) -> Callable:
	var owner: WeakRef = weakref(self)
	return func(fit_id: String) -> TYPES.Block:
		var service: Variant = owner.get_ref()
		if service == null:
			return TYPES.Block.of({})
		return service.anatomy_placement(id, fit_id)


# ---------------------------------------------------------------- provider actions
## Register or replace one provider template for `owner`; the cross-mod API's one mutating call.
func register_provider(owner: Node, descriptor: Dictionary) -> TYPES.ProviderResult:
	var out := TYPES.ProviderResult.new()
	out.id = str(descriptor.get("id", "")).strip_edges()
	out.source = str(descriptor.get("source", "")).strip_edges()
	if not is_instance_valid(owner) or not owner.is_inside_tree():
		out.errors.append("owner: must be a valid Node inside the scene tree")
		return out
	var result := PROVIDERS.register(owner.get_instance_id(),
		PROVIDERS.Descriptor.from_dict(descriptor))
	if result.ok:
		_on_providers_changed()
	return result


## Remove one provider layer owned by `owner_id`.
func unregister_provider(owner_id: int, id: String) -> bool:
	var removed := PROVIDERS.unregister(owner_id, id)
	if removed:
		_on_providers_changed()
	return removed


## Remove every layer owned by one Node; called when a provider leaves the tree.
func unregister_owner(owner_id: int) -> int:
	var removed := PROVIDERS.unregister_owner(owner_id)
	if removed > 0:
		_on_providers_changed()
	return removed


## Drop every provider layer.
func reset_providers() -> void:
	PROVIDERS.reset()
	_on_providers_changed()


func _on_providers_changed() -> void:
	placement_revision += 1
	_chars_generation = -1
	_char_stamp.clear()
	CHANGE.notify()


# ---------------------------------------------------------------- per-character reads
func preferences(id: String) -> TYPES.Block:
	return PROFILE.preferences(id, _read())


func default_preferences_for(base: TYPES.Block, id: String) -> TYPES.Block:
	return PROFILE.default_preferences_for(base, id)


func default_preferences(id: String) -> TYPES.Block:
	return PROFILE.default_preferences(id, _read())


func preferences_match(a: TYPES.Block, b: TYPES.Block) -> bool:
	return PROFILE.preferences_match(a, b)


## integration: her consent for the optional anatomy actions.
func consent(id: String) -> TYPES.Block:
	return TYPES.Block.of(PROFILE.consent(id, _read(), generation, PROVIDERS.revision))


## The identity half of a mare's resolved profile.
func profile_identity(id: String) -> TYPES.Block:
	return TYPES.Block.of(PROFILE.profile_identity(id, _read(), generation,
		PROVIDERS.revision))


func profile_participation(id: String) -> TYPES.Block:
	return PROFILE.profile_participation(id, _read(), generation, PROVIDERS.revision)


func profile_has_assertion(id: String) -> bool:
	return PROFILE.profile_has_assertion(id, _read(), generation, PROVIDERS.revision)


func profile_eligible(id: String) -> bool:
	return PROFILE.profile_eligible(id, _read(), generation, PROVIDERS.revision)


## Provider mod ids that registered a layer for one mare, in resolution order.
func provider_sources(id: String) -> Array[String]:
	return PROVIDERS.sources(id)


func default_participation_for(base: TYPES.Block, id: String) -> TYPES.Block:
	return PROFILE.default_participation_for(base, id)


func default_participation(id: String) -> TYPES.Block:
	return PROFILE.default_participation(id, _read())


func character_name(id: String) -> String:
	return PROFILE.character_name(id)


func aftercare_min(id: String) -> int:
	return PROFILE.aftercare_min(id, _read())


func cue_gap_value(value: float) -> float:
	return PROFILE.cue_gap_value(value)


func cue_gap(id: String) -> float:
	return PROFILE.cue_gap(id, _read())


## The merged default + per-character template actually used at runtime.
func template_for(id: String) -> TYPES.Block:
	return PROFILE.template_for(id, _read())


func pose(id: String, pose_id: String) -> TYPES.Block:
	return PROFILE.pose(id, pose_id, _read())


# ---------------------------------------------------------------- per-character writes
func save_preferences(id: String, preferences: TYPES.Block) -> void:
	_commit(PROFILE.save_preferences(id, preferences, _draft()))


func reset_preferences(id: String) -> void:
	_commit(PROFILE.reset_preferences(id, _draft()))


func save_consent(id: String, values: TYPES.Block) -> void:
	_commit(PROFILE.save_consent(id, values, _draft()))


func save_participation(id: String, values: TYPES.Block) -> void:
	_commit(PROFILE.save_participation(id, values, _draft()))


func reset_participation(id: String) -> void:
	_commit(PROFILE.reset_participation(id, _draft()))


# ---------------------------------------------------------------- anatomy placement
func anatomy_placement_default(id: String, fit_id: String = "") -> TYPES.Block:
	return PROFILE.placement_default(id, fit_id, _placement_values(), _placement_declared())


func anatomy_placement(id: String, fit_id: String = "") -> TYPES.Block:
	return PROFILE.placement(id, fit_id, _read(), _placement_values(), _placement_declared())


func anatomy_placement_has_override(id: String, fit_id: String = "") -> bool:
	return PROFILE.placement_has_override(id, fit_id, _read(), _placement_values(),
		_placement_declared())


## The player-part placement. It is one global block, never per-mare.
func anon_placement() -> TYPES.Block:
	return PROFILE.anon_placement(_anon_values(), _anon_declared())


## Store only the keys that differ from the mare's default. An empty diff removes the override.
func save_anatomy_placement(id: String, values: TYPES.Block, fit_id: String = "") -> void:
	_commit(PROFILE.save_placement(id, values, fit_id, _draft(), _placement_values(),
		_placement_declared()))


## Persist the global default from one placement action.
func save_anatomy_placement_default(values: TYPES.Block) -> void:
	_commit(PROFILE.save_placement_default(values, _draft(), _placement_paths(),
		_placement_declared()))


## Restore the shipped placement defaults.
func reset_anatomy_placement_default() -> void:
	_commit(PROFILE.reset_placement_default(_draft(), _placement_paths(), _placement_declared()))


func _placement_values() -> Dictionary:
	return {
		"offset_x": offset_x, "offset_y": offset_y, "offset_z": offset_z,
		"pitch_deg": pitch_deg, "scale": scale,
		"tail_y": tail_y, "tail_z": tail_z,
		"dock_y": dock_y, "dock_scale": dock_scale, "tail_tilt_deg": tail_tilt_deg,
	}


func _placement_declared() -> Dictionary:
	var out := {}
	for key: String in PLACEMENT_KEYS:
		out[key] = float(_decl(key).default)
	return out


func _placement_paths() -> Dictionary:
	var out := {}
	for key: String in PLACEMENT_KEYS:
		out[key] = _decl(key).path
	return out


func _anon_values() -> Dictionary:
	return {"offset_y": anon_offset_y, "offset_z": anon_offset_z, "scale": anon_scale}


func _anon_declared() -> Dictionary:
	return {
		"offset_y": float(_decl("anon_offset_y").default),
		"offset_z": float(_decl("anon_offset_z").default),
		"scale": float(_decl("anon_scale").default),
	}


# ---------------------------------------------------------------- the placement handle
## The debug editor's one typed handle: the resolved values, a nudge, the save and the reset.
func placement_draft(id: String, fit_id: String = "") -> TYPES.PlacementDraft:
	var draft := TYPES.PlacementDraft.new()
	draft._id = id
	draft._fit_id = fit_id
	draft._values = (anatomy_placement_default("", fit_id) if id == "default"
		else anatomy_placement(id, fit_id)).raw()
	var owner: WeakRef = weakref(self)
	draft._save = func(values: Dictionary) -> void:
		var service: Variant = owner.get_ref()
		if service == null:
			return
		if id == "default":
			service.save_anatomy_placement_default(TYPES.Block.of(values))
		else:
			service.save_anatomy_placement(id, TYPES.Block.of(values), fit_id)
	draft._reset = func() -> void:
		var service: Variant = owner.get_ref()
		if service == null:
			return
		if id == "default":
			service.reset_anatomy_placement_default()
		else:
			service.save_anatomy_placement(id, service.anatomy_placement_default(id, fit_id), fit_id)
	draft._has_override = func() -> bool:
		var service: Variant = owner.get_ref()
		return service != null and id != "default" \
			and service.anatomy_placement_has_override(id, fit_id)
	return draft


# ---------------------------------------------------------------- change notification
## Mark the placement view dirty without writing a player file. The cross-mod API calls this when a
## provider registers or leaves.
func bump_placement_revision() -> void:
	placement_revision += 1


## One pass: every subscriber re-reads what it caches, in registration order.
func apply_live() -> void:
	CHANGE.notify()


# ---------------------------------------------------------------- the page context
func _ui_context(debug_builder: Callable) -> TYPES.UiContext:
	var ctx := TYPES.UiContext.new()
	ctx.declarations = _decl_order
	ctx.store = Callable(self, "_store")
	ctx.section_open = Callable(self, "section_open")
	ctx.set_section_open = Callable(self, "set_section_open")
	ctx.reload = Callable(self, "_reload")
	ctx.debug = Callable(LOG, "debug")
	ctx.debug_builder = debug_builder
	ctx.chars = chars
	ctx.save_character = Callable(self, "_save_character")
	ctx.reset_character = Callable(self, "_reset_character")
	ctx.default_preferences = Callable(self, "default_preferences")
	ctx.preferences_match = Callable(self, "preferences_match")
	return ctx


## One mare's staged form: the sparse preference, consent and participation blocks.
func _save_character(id: String, preferences: TYPES.Block, consent: TYPES.Block,
		participation: TYPES.Block) -> void:
	var data := _draft()
	if PROFILE.preferences_match(preferences, PROFILE.default_preferences(id, data)):
		data = PROFILE.reset_preferences(id, data)
	else:
		data = PROFILE.save_preferences(id, preferences, data)
	data = PROFILE.save_consent(id, consent, data)
	data = PROFILE.save_participation(id, participation, data)
	_commit(data)


## Reset one mare's preference and participation overrides; consent stays a player choice.
func _reset_character(id: String) -> void:
	var data := _draft()
	data = PROFILE.reset_preferences(id, data)
	data = PROFILE.reset_participation(id, data)
	_commit(data)
