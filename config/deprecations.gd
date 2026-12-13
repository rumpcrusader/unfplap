extends RefCounted
## The retired settings whose stored value still has somewhere to go: a plain move, or the converter
## for a value whose shape changed. A retired key with no value to carry is a deleted declaration,
## not a rule here.


## One move. `target` moves a plain value; `map` decides for a value whose shape changed.
class Rule extends RefCounted:
	var path: String
	## Where a plain value moves; empty when `map` decides instead.
	var target: String = ""
	## The converter for a value whose shape changes.
	var map: Callable


	func _init(retired_path: String) -> void:
		path = retired_path


	func into(target_path: String) -> Rule:
		target = target_path
		return self


	func mapped(converter: Callable) -> Rule:
		map = converter
		return self


	## The document to merge into the file, or an empty one when the value is dropped.
	func apply(value: Variant) -> Dictionary:
		if map.is_valid():
			var result: Variant = map.call(value)
			return result if result is Dictionary else {}
		return {} if target.is_empty() else {target: value}


## Every move, in order; the caller runs them before the undeclared-key sweep.
static func rules() -> Array[Rule]:
	return _rules


## One setting whose value moves; declare it with its replacement below.
static func deprecated(path: String) -> Rule:
	return Rule.new(path)


## The moves, declared where their replacement lives. `map` turns the stored value into the
## dictionary to merge, or drops it; a move runs before the sweep, so its target must be declared.
static var _rules: Array[Rule] = [
	# Caress settings moved from pose blocks to one shared `caress.*` block.
	deprecated("presentation.standing.caress.palm_distance").into("caress.hover_m"),
	deprecated("presentation.missionary.caress.over_coat_m").into("caress.hover_m"),
	deprecated("presentation.standing.caress.ignore").into("caress.ignore"),
	deprecated("presentation.standing.caress.oval_across_m").into("caress.oval_across_m"),
	deprecated("presentation.standing.caress.oval_up_m").into("caress.oval_up_m"),
	deprecated("presentation.standing.caress.palm_scale.canon").into("caress.palm_scale.canon"),
	deprecated("presentation.standing.caress.palm_scale.mounting").into("caress.palm_scale.mounting"),
	deprecated("presentation.standing.caress.palm_scale.same height") \
		.into("caress.palm_scale.same height"),
	deprecated("presentation.standing.caress.palm_scale.hoers").into("caress.palm_scale.hoers"),
	# The dock used to be hidden by a `true` switch; keep the player's choice across the rename.
	deprecated("anatomy.hide_dock").mapped(func(value: Variant) -> Dictionary:
		return {"anatomy.show_dock": not bool(value)}),
	# The dock visibility and colour switches merged into one style pill. The colour lands first,
	# then `show_dock` overrides it with Hide when the dock was off.
	deprecated("anatomy.dock_color").mapped(func(value: Variant) -> Dictionary:
		return {"anatomy.dock_style": str(value)}),
	deprecated("anatomy.show_dock").mapped(func(value: Variant) -> Dictionary:
		return {} if bool(value) else {"anatomy.dock_style": "hide"}),
	# The perf switch became a four-way output pill; on printed and showed, off did neither.
	deprecated("debug_perf").mapped(func(value: Variant) -> Dictionary:
		return {"perf_mode": "both" if bool(value) else "none"}),
	# The hull precision became separate width and height cells.
	deprecated("debug.pantyhose_hull_resolution").mapped(func(value: Variant) -> Dictionary:
		return {"debug.pantyhose_hull_width": value, "debug.pantyhose_hull_height": value}),
	# The vulva trim moved from Anatomy to the Missionary section; keep a tuned value.
	deprecated("anatomy.vulva_pose_shift_mm").mapped(func(value: Variant) -> Dictionary:
		return {"presentation.missionary.size.canon.vulva_shift_mm": float(value)}),
	deprecated("anatomy.vulva_pose_pitch_deg").mapped(func(value: Variant) -> Dictionary:
		return {"presentation.missionary.size.canon.vulva_pitch_deg": float(value)}),
	# The six missionary geometry values became per-size. The old single value seeds Canon.
	deprecated("presentation.missionary.vulva_shift_mm").mapped(func(value: Variant) -> Dictionary:
		return {"presentation.missionary.size.canon.vulva_shift_mm": float(value)}),
	deprecated("presentation.missionary.vulva_pitch_deg").mapped(func(value: Variant) -> Dictionary:
		return {"presentation.missionary.size.canon.vulva_pitch_deg": float(value)}),
	deprecated("presentation.missionary.vulva_depth_shift_mm").mapped(func(value: Variant) -> Dictionary:
		return {"presentation.missionary.size.canon.vulva_depth_shift_mm": float(value)}),
	deprecated("presentation.missionary.vulva_hug_mm").mapped(func(value: Variant) -> Dictionary:
		return {"presentation.missionary.size.canon.vulva_hug_mm": float(value)}),
	deprecated("presentation.missionary.head_clearance_mm").mapped(func(value: Variant) -> Dictionary:
		return {"presentation.missionary.size.canon.head_clearance_mm": float(value)}),
	deprecated("presentation.missionary.gaze_offset_mm").mapped(func(value: Variant) -> Dictionary:
		return {"presentation.missionary.size.canon.gaze_offset_mm": float(value)}),
	# Thrust sensitivity is now a physical scale: pixels per centimetre of hip travel. The old
	# value was pixels for one full stroke; 20 cm is the reference shaft, so its feel is kept.
	deprecated("thrust.pixels_per_full").mapped(func(value: Variant) -> Dictionary:
		return {"thrust.pixels_per_cm": float(value) / 20.0}),
]
