extends RefCounted
## One retired settings key: where its stored value moves, or the converter that replaces it, and
## the list of every retired key this build knows.


## One retired key. `target` moves a plain value; `map` decides for a value whose shape changed.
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


## Every retired key, applied on every load so a retired key can never linger.
static func rules() -> Array[Rule]:
	return _rules


## One retired setting; list it with its replacement below.
static func deprecated(path: String) -> Rule:
	return Rule.new(path)


## Retired settings, declared where their replacement lives. `map` turns the stored value into the
## dictionary to merge, or drops it; applied before the defaults merge, so no retired key lingers.
static var _rules: Array[Rule] = [
	# Caress settings moved from pose blocks to one shared `caress.*` block.
	deprecated("presentation.standing.caress.palm_distance").into("caress.hover_m"),
	deprecated("presentation.missionary.caress.over_coat_m").into("caress.hover_m"),
	deprecated("presentation.missionary.caress.normal_deg_s").into("caress.normal_deg_s"),
	deprecated("presentation.missionary.caress.contact_smooth").into("caress.contact_smooth"),
	deprecated("presentation.standing.caress.ignore").into("caress.ignore"),
	deprecated("presentation.standing.caress.oval_across_m").into("caress.oval_across_m"),
	deprecated("presentation.standing.caress.oval_up_m").into("caress.oval_up_m"),
	deprecated("presentation.standing.caress.palm_scale.canon").into("caress.palm_scale.canon"),
	deprecated("presentation.standing.caress.palm_scale.mounting").into("caress.palm_scale.mounting"),
	deprecated("presentation.standing.caress.palm_scale.same height") \
		.into("caress.palm_scale.same height"),
	deprecated("presentation.standing.caress.palm_scale.hoers").into("caress.palm_scale.hoers"),
	# Retired caress switches and tuning with no replacement. The caress always uses the posed
	# coat surface now, so the old precise switch has no value to carry over.
	deprecated("features.caress_surface"),
	deprecated("features.caress_hand_shape"),
	deprecated("features.caress_reach_body_m"),
	deprecated("features.caress_reach_stretch"),
	deprecated("presentation.missionary.caress.along_m"),
	deprecated("presentation.missionary.caress.oval_scale"),
	# The dock used to be hidden by a `true` switch; keep the player's choice across the rename.
	deprecated("anatomy.hide_dock").mapped(func(value: Variant) -> Dictionary:
		return {"anatomy.show_dock": not bool(value)}),
	# The dock visibility and colour switches merged into one style pill. The colour lands first,
	# then `show_dock` overrides it with Hide when the dock was off.
	deprecated("anatomy.dock_color").mapped(func(value: Variant) -> Dictionary:
		return {"anatomy.dock_style": str(value)}),
	deprecated("anatomy.show_dock").mapped(func(value: Variant) -> Dictionary:
		return {} if bool(value) else {"anatomy.dock_style": "hide"}),
	# The marked-area caress path is the only standing path; the switch is retired.
	deprecated("features.caress_areas"),
	# The act key always accepts and the Agreement owns visibility; both switches are retired.
	deprecated("relationship.sex_start"),
	deprecated("features.act_public_offer"),
	# The missionary view is his own eye now, so the eye/shot switch and its third-person deviation
	# are retired with no value to carry over.
	deprecated("presentation.missionary.camera_mode"),
	deprecated("presentation.missionary.third_person"),
	# The relationship rows always decide; the one-switch bypass is retired.
	deprecated("relationship.ignore_gates"),
	# Acts always end an active cuddle; the switch is retired.
	deprecated("features.allow_act_during_cuddle"),
	# The body slap only fires at true contact; the gap epsilon is retired.
	deprecated("thrust.contact_gap_m"),
	# The tip rests at her entrance before the first thrust; the standoff is fixed at zero.
	deprecated("anatomy.back_out_m"),
	# A climax has no inside/outside finish choice; the finish selection is retired.
	deprecated("features.anatomy_finish"),
	# Only the base-game squee plays at her climax; the pack wet layer is retired.
	deprecated("features.act_climax"),
	# Her climax always runs the full Kissing fidget set; the switch is retired.
	deprecated("features.kissing_full_fidgets"),
	# The pose framework no longer speaks to Idle Life; the stretch integration is retired.
	deprecated("features.idle_life_stretch"),
	# Standing Anon always keeps the game's stepping feet; the planted-body switches are retired.
	deprecated("features.standing_plant_feet"),
	deprecated("presentation.standing.plant_spread_m"),
	# Unprompted act lines and their fresh-angle wording are always on; both switches are retired.
	deprecated("features.act_lines"),
	deprecated("features.act_line_angles"),
	# The standing VR act always starts on a headset, so the switch has nothing left to gate.
	deprecated("features.anatomy_vr"),
	# One mare bits mesh ships with the pack; the mesh choice is retired.
	deprecated("anatomy.mare_bits"),
	# The coat line always follows the body coat; the strength switch is retired.
	deprecated("anatomy.coat_follow"),
	# The separate log switch folded into the debug switch.
	deprecated("debug_logs"),
	# The perf switch became a four-way output pill; on printed and showed, off did neither.
	deprecated("debug_perf").mapped(func(value: Variant) -> Dictionary:
		return {"perf_mode": "both" if bool(value) else "none"}),
	# The hull precision became separate width and height cells.
	deprecated("debug.pantyhose_hull_resolution").mapped(func(value: Variant) -> Dictionary:
		return {"debug.pantyhose_hull_width": value, "debug.pantyhose_hull_height": value}),
	# The adapter rebuilds the hull every frame, so there is no refresh rate to tune.
	deprecated("debug.pantyhose_update_hz"),
	# Missionary is one authored pose and one authored shot now; the correction stack, its neck
	# offsets and its frozen-shot tuning are retired.
	deprecated("presentation.missionary.authored_base"),
	deprecated("presentation.missionary.forward"),
	deprecated("presentation.missionary.height"),
	deprecated("presentation.missionary.pitch_deg"),
	deprecated("presentation.missionary.pullback"),
	deprecated("presentation.missionary.side"),
	deprecated("presentation.missionary.pose_hold"),
	# The authored pose holds the belly; the tilt is retired.
	deprecated("presentation.missionary.belly_down_deg"),
	# The authored shots are the whole framing now: the live shot offsets, the side-lean travel and
	# the upper-body base lean are retired.
	deprecated("presentation.missionary.side_lean"),
	deprecated("presentation.missionary.upper_lean_deg"),
	deprecated("presentation.missionary.shot_forward"),
	deprecated("presentation.missionary.shot_height"),
	deprecated("presentation.missionary.shot_side"),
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
	# The act always shows and poses Anon's body, so the anatomy master no longer gates it.
	deprecated("features.anatomy_bed_body"),
	deprecated("presentation.missionary.head_pitch_deg"),
	deprecated("presentation.missionary.head_roll_deg"),
	deprecated("presentation.missionary.neck1_deg"),
	deprecated("presentation.missionary.neck2_deg"),
	deprecated("presentation.missionary.neck_roll_deg"),
	# Pack foley is always on; the switch is retired.
	deprecated("features.act_foley"),
	# The pack climax moan is gone; the wet finish keeps its own switch.
	deprecated("features.act_vocals"),
	# Act history is always recorded; the switch is retired.
	deprecated("features.act_history"),
	# Act faces always play; the switch is retired.
	deprecated("features.act_faces"),
	# Bystander lines are always on and the body-yaw debug aid is gone; both switches are retired.
	deprecated("features.act_bystanders"),
	deprecated("player.body_yaw_deg"),
	# Thrust sensitivity is now a physical scale: pixels per centimetre of hip travel. The old
	# value was pixels for one full stroke; 20 cm is the reference shaft, so its feel is kept.
	deprecated("thrust.pixels_per_full").mapped(func(value: Variant) -> Dictionary:
		return {"thrust.pixels_per_cm": float(value) / 20.0}),
	# The single wink multiplier became an explicit opening range. Map the old 45-88% authored
	# spread through the saved multiplier so the same beats are kept.
	deprecated("anatomy.wink_peak").mapped(func(value: Variant) -> Dictionary:
		var peak := maxf(float(value), 0.0)
		return {
			"anatomy.wink_open_min": clampf(0.45 * peak, 0.0, 1.0),
			"anatomy.wink_open_max": clampf(0.88 * peak, 0.0, 1.0),
		}),
]
