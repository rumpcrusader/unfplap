extends RefCounted
## The readiness bands and the cue words one act reads, in one table. The act's readiness part
## raises the cue and words it from here; the dialogue scheduler paces a line by the same values.
## Pure values and words: no scene, no settings, no per-act state.

## The meter at which she is close, and the meter at which she starts wanting more.
const CLOSE_AT := 65.0
const WANTING_AT := 40.0
## The shortest and the longest gap the per-mare cue gap is clamped to.
const CUE_GAP_MIN_S := 8.0
const CUE_GAP_MAX_S := 30.0


## Her readiness band: overwhelmed first, then the two meter thresholds.
static func mood_for(readiness: float, overwhelmed: float) -> String:
	if overwhelmed > 0.0:
		return "overwhelmed"
	if readiness >= CLOSE_AT:
		return "close"
	if readiness >= WANTING_AT:
		return "wanting"
	return "warming"


## The cue sentence from the wanted and the given axes. No units, no numbers, third person.
static func base_cue(preferences: Dictionary, overwhelmed: float, readiness: float,
		intensity: String, pattern: String) -> String:
	if overwhelmed > 0.0:
		return "She's overwhelmed."
	if readiness >= CLOSE_AT:
		return "She is close."
	var wanted_intensity := str(preferences.get("intensity", "firm"))
	var intensity_match := not intensity.is_empty() and intensity == wanted_intensity
	if not intensity.is_empty() and not intensity_match:
		if wanted_intensity == "soft":
			return "She wants it softer."
		if wanted_intensity == "rough":
			return "She wants it harder."
		return "She wants it firmer." if intensity == "soft" else "She wants it softer."
	var wanted_pattern := str(preferences.get("pattern", "steady"))
	var pattern_match := not pattern.is_empty() and pattern == wanted_pattern
	if not pattern.is_empty() and not pattern_match:
		match wanted_pattern:
			"teasing":
				return "She wants to be teased."
			"quick":
				return "She wants it quicker."
		return "She wants a steadier rhythm."
	if intensity_match and pattern_match:
		return "She likes that."
	return "She wants you to keep going."
