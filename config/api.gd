extends RefCounted
## Holds the merged player document, the merged cast and the settings page for the process.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const CATALOG := preload("res://mods/unfplap/config/catalog.gd")
const DOCUMENT := preload("res://mods/unfplap/config/document.gd")
const MIGRATIONS := preload("res://mods/unfplap/config/migrations.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const FILE_IO := preload("res://mods/unfplap/config/file.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("config/api")
const UI := preload("res://mods/unfplap/config/ui/page.gd")
const PLACEMENT := preload("res://mods/unfplap/config/placement.gd")
const SIZES := preload("res://mods/unfplap/config/sizes.gd")
## The stable-id boundary every configured id passes before it becomes a cast key.
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
## Cross-mod provider layers, merged over the shipped roster.
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")

## The one instance every consumer reads by preload: `preload(".../config/api.gd").CFG`.
static var CFG := new()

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
var perf_mode: String = ""
var caress_debug: bool = false
var hover_m: float = 0.0
var ignore: Array[String]
var oval_across_m: float = 0.0
var oval_up_m: float = 0.0
var canon: float = 0.0
var hoers: float = 0.0
var mounting: float = 0.0
var same_height: float = 0.0
var bob: float = 0.0
var surge: float = 0.0
var anatomy_oral: bool = false
var anatomy_holes: bool = false
var anon_size_match: float = 0.0
var disable_fold_coloring: bool = false
var free_look: bool = false
var facesit_sit_mm: float = 0.0
var ride_pitch_deg: float = 0.0
var ride_smoothing_s: float = 0.0
var ride_torso_m: float = 0.0
var cowgirl_vulva_drop_mm: float = 0.0
var cowgirl_palm_angle_deg: float = 0.0
var cowgirl_kiss_reach_cm: float = 0.0
var cowgirl_kiss_lean_deg: float = 0.0
var cowgirl_anon_lift_mm: float = 0.0
var cowgirl_cock_pitch_deg: float = 0.0
var cowgirl_pin_front_hooves: bool = true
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
var thrust_ear_twitch: bool = false
var camera_forward_m: float = 0.0
var camera_pitch_deg: float = 0.0
var gap_offset_m: float = 0.0
var standing_anon_canon: float = 0.0
var standing_anon_mounting: float = 0.0
var standing_anon_same_height: float = 0.0
var standing_anon_hoers: float = 0.0
var standing_anon_royal: float = 0.0
var stool_gap_m: float = 0.0
var stool_height_m: float = 0.0
var glance_back_speed: float = 0.0
var torso_angle_deg: float = 0.0
var camera_yaw_deg: float = 0.0
var lean_drop: float = 0.0
var lean_forward: float = 0.0
var lean_side: float = 0.0
var mouth_drop: float = 0.0
var mouth_forward: float = 0.0
var mouth_right: float = 0.0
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
var coat_cut_margin_mm: float = 0.0
var jiggle_still: float = 0.0
var still_oval: float = 0.0
var still_fade: float = 0.0
var still_height_mm: float = 0.0
var draw_still_zones: bool = false
var coat_line: bool = true
var draw_coat_line: bool = false
var promiscuity: String = ""
var estrus_cycle: bool = false
var act_speech_feel: bool = false
var kissing_reactions: bool = false
var queen_wing_flutter: bool = false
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
## The provider layer era; the identity record's cache key. Read live from the layer store.
var provider_revision: int:
	get:
		return PROVIDERS.revision
## Bumped on every load and every write; a cached read compares it.
var generation := 0
## Bumped whenever the placement view can have changed; the anatomy controller re-reads on it.
var placement_revision := 0

## The shared change signal, aliased so a consumer connects to `C.updated`.
var updated: Signal = CHANGE.updated

## Emitted only when Enable debug's stored value changes; the entry connects it to the log gate.
signal debug_mode_changed(enabled: bool)

## Emitted only when Perf output's console half changes; on means Log or Both. It is the console
## output, not the whole profiler: Show keeps the profiler measuring with this off.
signal perf_enabled(enabled: bool)

## Emitted only when Perf output's panel half changes; on means Show or Both.
signal perf_view_enabled(enabled: bool)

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
var _game_settings: Node = null
var _game_change := Callable()
## The merged cast, built lazily and refreshed in place; `default` is the one global entry.
var _chars: Dictionary[String, TYPES.CharacterConfiguration] = {}
var _chars_generation := -1
var _chars_revision := -1
var _char_stamp: Dictionary = {}
## Id -> the record a lookup built while the cast did not hold it, for one settings generation and
## provider revision. The cast is still the authority; this only keeps a hot lookup from rebuilding
## a template the cast never received.
var _lookup: Dictionary[String, TYPES.CharacterConfiguration] = {}
var _lookup_stamp := -1


func _init() -> void:
	_decl_order = CATALOG.build()
	# The shipped defaults are resolved before any field is read; the base document itself is built
	# again by the load, which is where the player files join it.
	DOCUMENT.shipped_base(_decl_order)
	for d: TYPES.Declaration in _decl_order:
		if _decls.has(d.name):
			L.error("duplicate declaration %s", [d.name])
		_decls[d.name] = d
		# A weak handle, so the catalogue never keeps the service alive through a cycle.
		d._owner = weakref(self)
	_assert_parity()
	_apply_values_from(SHIPPED_DATA.settings())


# ---------------------------------------------------------------- lifecycle
## The boot load: read both player files, migrate, merge, write the pair back, refresh the game
## mirrors and the fields, then hook the game signal. False means the shipped document is invalid.
func load() -> bool:
	if not _loaded:
		_load()
	return DOCUMENT.shipped_valid()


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
	# The engine's own `load` would win over a bare call here, so the boot load is named in full.
	self.load()


# ---------------------------------------------------------------- the write funnel
## The one write funnel: sanitise, assign the field, persist the value and notify.
func _store(d: TYPES.Declaration, value: Variant) -> void:
	var clean: Variant = _field_value(d, value)
	var data := _draft()
	DOCUMENT.write_path(data, d.path, _json_value(d, clean))
	_commit(data)


## The write by name the debug controls and suites use; a name with no declaration is ignored.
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
func debug_select_placement_target(value: String) -> void:
	_set_value("edit_target", value)


## The act's live shape control keeps the waveform the player last chose.
func set_auto_shape(value: String) -> void:
	_set_value("curve", value)


## The declaration behind a name; placement resolution reads its shipped default from here.
func _decl(name: String) -> TYPES.Declaration:
	return _decls.get(name) as TYPES.Declaration


## A settings edit: write the document, then the one change pass.
func _commit(data: Dictionary) -> void:
	_write(data)
	CHANGE.notify()


func _write(data: Dictionary) -> void:
	_cache = data
	generation += 1
	placement_revision += 1
	_lookup.clear()
	_lookup_stamp = -1
	_apply_values_from(_cache)
	if not FILE_IO.write_pair(FILE_IO.paths(), DOCUMENT.settings_document(_cache),
			DOCUMENT.characters_document(_cache)):
		L.error("the new value is live in memory but was not saved")


## Assign every field from a document. The stored value is sanitised once here, so a field read is
## always in its declared bounds and a hot consumer never clamps.
func _apply_values_from(data: Dictionary) -> void:
	var was_debug := debug_mode
	var was_logging := _perf_logging(perf_mode)
	var was_showing := _perf_showing(perf_mode)
	for d: TYPES.Declaration in _decl_order:
		var raw: Variant = DOCUMENT.read_path(data, d.path, d.default)
		set(d.name, _field_value(d, raw))
	if debug_mode != was_debug:
		debug_mode_changed.emit(debug_mode)
	var logging := _perf_logging(perf_mode)
	if logging != was_logging:
		perf_enabled.emit(logging)
	var showing := _perf_showing(perf_mode)
	if showing != was_showing:
		perf_view_enabled.emit(showing)


## Perf output's console half: Log and Both print the window.
func _perf_logging(mode: String) -> bool:
	return mode == "log" or mode == "both"


## Perf output's panel half: Show and Both draw the window.
func _perf_showing(mode: String) -> bool:
	return mode == "show" or mode == "both"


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
			L.error("field %s has no declaration", [name])
	for d: TYPES.Declaration in _decl_order:
		if not fields.has(d.name):
			L.error("declaration %s has no field", [d.name])


# ---------------------------------------------------------------- section state
## A section's open state, remembered in the user settings under `ui.sections`. The Debug block
## starts collapsed; every other section starts open.
func _section_open(tab: String, group: String) -> bool:
	var ui: Variant = _read().get("ui")
	var sections: Variant = (ui as Dictionary).get("sections") if ui is Dictionary else null
	if not sections is Dictionary:
		return group != "Debug"
	return bool((sections as Dictionary).get(tab + "/" + group, group != "Debug"))


func _set_section_open(tab: String, group: String, open: bool) -> void:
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
	var settings := _settings_node(loop.root)
	if not is_instance_valid(settings):
		return
	_game_settings = settings
	if settings.has_signal("changed"):
		if not _game_change.is_valid():
			# A weak handle, so the game's own signal never keeps the config service alive past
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


## The game's settings autoload under the given root; null when the tree is not ready.
static func _settings_node(root: Node) -> Node:
	if not is_instance_valid(root):
		return null
	return root.get_node_or_null("Settings")


## One game setting by its dotted key; empty when the settings node has no reader.
static func _setting_string(settings: Node, key: String) -> String:
	if not is_instance_valid(settings) or not settings.has_method("get_value"):
		return ""
	return str(settings.call("get_value", key))


## The game's Anon height scale; the ordinary 1.0 when the settings node has no such op.
static func _anon_height_scale(settings: Node) -> float:
	if not is_instance_valid(settings) or not settings.has_method("anon_height_scale"):
		return 1.0
	return float(settings.call("anon_height_scale"))


## The game's Ponese TTS switch; false when the settings node has no such op.
static func _tts_enabled(settings: Node) -> bool:
	if not is_instance_valid(settings) or not settings.has_method("tts_enabled"):
		return false
	return bool(settings.call("tts_enabled"))


## Re-read the four game values and emit the same `updated` a settings edit emits.
func _refresh_game() -> void:
	if not is_instance_valid(_game_settings):
		pony_size = "canon"
		caption_mode = ""
		anon_height_scale = 1.0
		tts_enabled = false
		CHANGE.notify()
		return
	pony_size = _setting_string(_game_settings, "ponies/size")
	caption_mode = _setting_string(_game_settings, "access/speech_text")
	anon_height_scale = _anon_height_scale(_game_settings)
	tts_enabled = _tts_enabled(_game_settings)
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


## The seven missionary numbers for the current size preset, resolved together.
func missionary_size() -> SIZES.MissionarySize:
	return SIZES.missionary_size(self)


# ---------------------------------------------------------------- the merged view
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
	_lookup.clear()
	_lookup_stamp = -1
	var paths := FILE_IO.paths()
	var loaded := DOCUMENT.load(paths, _decl_order)
	var data: Dictionary = loaded["data"]
	_cache = data
	# A missing or malformed shipped document is a shipped-data error: the load answers nothing, so
	# no partial profile is read, migrated, written or hooked over it.
	if data.is_empty():
		return
	placement_revision += 1
	_apply_values_from(data)
	_hook_game()
	if FILE_IO.write_pair(paths, DOCUMENT.settings_document(data),
			DOCUMENT.characters_document(data)):
		MIGRATIONS.archive(str(loaded["mare_path"]))
		MIGRATIONS.archive(str(loaded["anon_path"]))


# ---------------------------------------------------------------- the merged cast
## The complete record for any id. An id the cast holds returns its shared entry; every other id is
## kept for this generation and provider revision so a repeated lookup does not build a template
## again. An unknown id still does not join the cast.
func char(id: String) -> TYPES.CharacterConfiguration:
	var key := PONY_ID.original_id(id.strip_edges())
	var stamp := _stamp()
	var existing: Variant = _chars.get(key)
	if existing is TYPES.CharacterConfiguration:
		var c := existing as TYPES.CharacterConfiguration
		if int(_char_stamp.get(key, -1)) != stamp:
			PROFILE.refresh_character(c, _read(), generation, PROVIDERS.revision, true)
			_char_stamp[key] = stamp
		return c
	if _lookup_stamp != stamp:
		_lookup.clear()
		_lookup_stamp = stamp
	var memo: Variant = _lookup.get(key)
	if memo is TYPES.CharacterConfiguration:
		return memo as TYPES.CharacterConfiguration
	var made := PROFILE.build_character(key, _read(), generation, PROVIDERS.revision,
		_placement_for(key), PROFILE.is_known(key), _placement_override_for(key))
	_lookup[key] = made
	return made


## Add or refresh a live adult mare in the merged cast, then notify.
func track(id: String) -> void:
	var key := PONY_ID.original_id(id.strip_edges())
	if key.is_empty() or key == "anon" or key == "default":
		return
	var existing: Variant = _chars.get(key)
	if existing is TYPES.CharacterConfiguration:
		PROFILE.refresh_character(existing as TYPES.CharacterConfiguration, _read(), generation,
			PROVIDERS.revision, true)
	else:
		_chars[key] = PROFILE.build_character(key, _read(), generation, PROVIDERS.revision,
			_placement_for(key), true)
	_char_stamp[key] = _stamp()
	_lookup.erase(key)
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
				PROVIDERS.revision, _placement_for(id), PROFILE.is_known(id),
				_placement_override_for(id))
		_char_stamp[id] = _stamp()
	_chars = next
	_lookup.clear()
	_lookup_stamp = -1


func _placement_for(id: String) -> Callable:
	var owner: WeakRef = weakref(self)
	return func(fit_id: String) -> Dictionary:
		var service: Variant = owner.get_ref()
		if service == null:
			return {}
		return PLACEMENT.anatomy(service, id, fit_id)


## The same handle for the override question the tail seat asks of a record.
func _placement_override_for(id: String) -> Callable:
	var owner: WeakRef = weakref(self)
	return func(fit_id: String) -> bool:
		var service: Variant = owner.get_ref()
		if service == null:
			return false
		return PLACEMENT.has_override(service, id, fit_id)


# ---------------------------------------------------------------- provider actions
## Register or replace one provider template for `owner`; the cross-mod API's one mutating call.
func register_provider(owner: Node, descriptor: Dictionary) -> TYPES.ProviderResult:
	var out := TYPES.ProviderResult.new()
	out.id = PONY_ID.original_id(str(descriptor.get("id", "")).strip_edges())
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
	var removed := PROVIDERS.unregister(owner_id, PONY_ID.original_id(id.strip_edges()))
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
	_lookup.clear()
	_lookup_stamp = -1
	CHANGE.notify()


# ---------------------------------------------------------------- the debug placement writes
## The resolved placement values for one debug row, in `PLACEMENT.KEYS` order.
func debug_placement_values(id: String, fit_id: String = "") -> PackedFloat64Array:
	var row: Dictionary = PLACEMENT.default_for(self, "", fit_id) if id == "default" \
		else PLACEMENT.anatomy(self, id, fit_id)
	var out := PackedFloat64Array()
	for key: String in PLACEMENT.KEYS:
		out.append(float(row.get(key, 0.0)))
	return out


## Persist one debug placement row through the service's one funnel.
func debug_placement_save(id: String, fit_id: String, values: PackedFloat64Array) -> void:
	var row := {}
	for index: int in PLACEMENT.KEYS.size():
		row[PLACEMENT.KEYS[index]] = values[index]
	if id == "default":
		PLACEMENT.save_default(self, row)
	else:
		PLACEMENT.save(self, id, row, fit_id)


## Reset one debug placement row to its resolved default.
func debug_placement_reset(id: String, fit_id: String = "") -> void:
	if id == "default":
		PLACEMENT.reset_default(self)
	else:
		PLACEMENT.save(self, id, PLACEMENT.default_for(self, id, fit_id), fit_id)


# ---------------------------------------------------------------- change notification
# ---------------------------------------------------------------- the page context
func _ui_context(debug_builder: Callable) -> Dictionary:
	return {
		"declarations": _decl_order,
		"store": Callable(self, "_store"),
		"section_open": Callable(self, "_section_open"),
		"set_section_open": Callable(self, "_set_section_open"),
		"reload": Callable(self, "_reload"),
		"debug": Callable(L, "debug"),
		"debug_builder": debug_builder,
		"chars": chars,
		"save_character": Callable(self, "_save_character"),
		"reset_character": Callable(self, "_reset_character"),
		"default_preferences": func(id: String) -> Dictionary:
			return PROFILE.default_preferences(id, _read()),
		"preferences_match": Callable(PROFILE, "preferences_match"),
	}


## One mare's staged form: the sparse preference, consent and participation blocks.
func _save_character(id: String, preferences: Dictionary, consent: Dictionary,
		participation: Dictionary) -> void:
	var key := PONY_ID.original_id(id.strip_edges())
	var data := _draft()
	if PROFILE.preferences_match(preferences, PROFILE.default_preferences(key, data)):
		data = PROFILE.reset_preferences(key, data)
	else:
		data = PROFILE.save_preferences(key, preferences, data)
	data = PROFILE.save_consent(key, consent, data)
	data = PROFILE.save_participation(key, participation, data)
	_commit(data)


## Reset one mare's preference and participation overrides; consent stays a player choice.
func _reset_character(id: String) -> void:
	var key := PONY_ID.original_id(id.strip_edges())
	var data := _draft()
	data = PROFILE.reset_preferences(key, data)
	data = PROFILE.reset_participation(key, data)
	_commit(data)
