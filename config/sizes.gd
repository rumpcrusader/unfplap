extends RefCounted
## One size preset's resolved missionary numbers, read together from the size mirror and the seven
## tuning rows. The service passes itself in; no config module preloads the facade.

## One preset's numbers, in the units their consumers read: millimetres, degrees and a factor.
class MissionarySize extends RefCounted:
	var vulva_shift_mm := 0.0
	var pitch_deg := 0.0
	var depth_shift_mm := 0.0
	var hug_mm := 0.0
	var head_clearance_mm := 0.0
	var gaze_offset_mm := 0.0
	var palm_scale := 1.0


## The row for the size preset the service currently reports.
static func missionary_size(config) -> MissionarySize:
	var out := MissionarySize.new()
	var size := str(config.pony_size)
	out.vulva_shift_mm = _pick(config.vulva_shift_mm_canon, config.vulva_shift_mm_mounting,
		config.vulva_shift_mm_same_height, config.vulva_shift_mm_hoers, size)
	out.pitch_deg = _pick(config.vulva_pitch_deg_canon, config.vulva_pitch_deg_mounting,
		config.vulva_pitch_deg_same_height, config.vulva_pitch_deg_hoers, size)
	out.depth_shift_mm = _pick(config.vulva_depth_shift_mm_canon,
		config.vulva_depth_shift_mm_mounting, config.vulva_depth_shift_mm_same_height,
		config.vulva_depth_shift_mm_hoers, size)
	out.hug_mm = _pick(config.missionary_vulva_hug_mm_canon,
		config.missionary_vulva_hug_mm_mounting, config.missionary_vulva_hug_mm_same_height,
		config.missionary_vulva_hug_mm_hoers, size)
	out.head_clearance_mm = _pick(config.head_clearance_mm_canon,
		config.head_clearance_mm_mounting, config.head_clearance_mm_same_height,
		config.head_clearance_mm_hoers, size)
	out.gaze_offset_mm = _pick(config.gaze_offset_mm_canon, config.gaze_offset_mm_mounting,
		config.gaze_offset_mm_same_height, config.gaze_offset_mm_hoers, size)
	match size:
		"canon":
			out.palm_scale = config.canon
		"mounting":
			out.palm_scale = config.mounting
		"same height":
			out.palm_scale = config.same_height
		"hoers":
			out.palm_scale = config.hoers
	return out


## The preset's value, or the canon row outside the four presets the game offers.
static func _pick(canon: float, mounting: float, same_height: float, hoers: float,
		size: String) -> float:
	match size:
		"mounting":
			return mounting
		"same height":
			return same_height
		"hoers":
			return hoers
	return canon
