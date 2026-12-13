extends RefCounted
## Pure act expression mapping: the mood face table, the held post-act face and the prompt hints.
## No scene access. Every face name is checked against the expression table the caller passes.

const MOOD_FACES := {
	"neutral": "",
	"happy": "happy",
	"amused": "amused",
	"relaxed": "relaxed",
	"shy": "shy",
	"sad": "sad",
	"annoyed": "annoyed",
	"angry": "angry",
	"surprised": "surprised",
	"confused": "confused",
}


## True when the game's table this caller passed names the face.
static func valid_face(face: String, line_faces: Dictionary) -> bool:
	return line_faces.has(face)


## The held face after an act. Positive and non-early neutral acts keep a light, relaxed face;
## bad acts show their summary mood.
static func face_for_summary_hold(summary: Dictionary) -> String:
	if summary.is_empty():
		return ""
	if bool(summary.get("stopped", false)):
		return "angry" if str(summary.get("tolerance", "normal")) == "strict" else "annoyed"
	var severe := bool(summary.get("severe", false))
	var early := bool(summary.get("early", false))
	var grade := str(summary.get("grade", "neutral"))
	if severe:
		return "annoyed"
	if grade == "bad":
		return "sad"
	if early:
		return ""
	if bool(summary.get("reward", false)):
		return "relaxed"
	return ""


static func moment_faces(moment: String, mood := "") -> Array:
	match moment:
		"cue":
			match mood:
				"overwhelmed":
					return ["sad", "annoyed", "shy"]
				"close":
					return ["affectionate", "anticipation", "shy"]
			return ["relaxed", "shy", "affectionate", "amused", "happy", "ooo", "anticipation"]
		"climax":
			return ["shy", "delighted", "affectionate", "ooo"]
		"end_early":
			return ["sad", "annoyed", "relaxed"]
		"bystander":
			return ["amused", "surprised", "confused", "shy"]
		"ask":
			return ["shy", "anticipation", "affectionate", "amused"]
		"invite":
			return ["affectionate", "anticipation", "shy"]
		"tolerance_warning":
			return ["annoyed", "sad"]
		"tolerance_stop":
			return ["angry", "annoyed"]
		"history_refusal":
			return ["sad", "annoyed", "relaxed"]
	return []


## Short private prompt hint. Voice emotions belong in the prompt/fallback, not in face names; the
## feeling tag goes after the spoken words, where the game's impression parser reads it.
static func prompt_note(moment: String, mood := "") -> String:
	var names := moment_faces(moment, mood)
	if names.is_empty():
		return ""
	var tags: PackedStringArray = []
	for name: String in names:
		tags.append("[face:%s]" % name)
	return " Face: you may start the line with one of %s if it fits. If the moment genuinely " \
		% ", ".join(tags) \
		+ "changes how you feel, you may add the game's feeling tag after your spoken words, " \
		+ "such as [mood: annoyed]."
