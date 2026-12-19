extends RefCounted
## The act cue catalogue on the game's bounded interaction-sound mixer: event names, catalogue
## specs and the level delta each cue passes. The voices, cooldowns and bus belong to the game
## mixer; this module owns no players.

const CATALOGUE := preload("res://mods/unfplap/audio/cues.gd")

## The prefix every act cue uses in the game's interaction-sound catalogue.
const EVENT_PREFIX := "unfplap_"


## The catalogue event name for one cue; "" for no cue.
static func event_name(cue: int) -> String:
	var label := CATALOGUE.cue_label(cue)
	return EVENT_PREFIX + label if not label.is_empty() else ""


## The foley event specs for the mixer: each cue's own streams, level, distance, cooldown, pitch
## spread and voice budget. A stroke cue ranks above a slide so the shared pool steals a quiet
## transition first.
static func event_specs() -> Dictionary:
	var out := {}
	for cue: int in CATALOGUE.CUES:
		var config: Dictionary = CATALOGUE.CUES[cue]
		out[event_name(cue)] = {
			"streams": config.get("streams", []),
			"volume_db": float(config.get("volume_db", -20.0)),
			"distance": float(config.get("distance", 6.0)),
			"cooldown": float(config.get("cooldown", 0.0)),
			"pitch_min": float(config.get("pitch_min", 0.94)),
			"pitch_max": float(config.get("pitch_max", 1.06)),
			"priority": 2 if cue in [CATALOGUE.Cue.PLAP_FIRM, CATALOGUE.Cue.PLAP_ROUGH] else 1,
			"concurrency": maxi(1, int(config.get("voices", 2))),
			"spatial": true,
			"world_audio": true,
			"bus": "SFX",
		}
	return out


## The event volume delta that carries the strength gain and any extra decibels.
static func play_volume_db(strength: float, extra_db: float = 0.0) -> float:
	return lerpf(-CATALOGUE.STRENGTH_GAIN_DB, 0.0,
		clampf(strength, 0.0, 1.0)) + extra_db
