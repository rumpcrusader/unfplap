extends RefCounted
## The General tab's declarations, in panel order. A declaration's position here is its
## position on the page; the catalogue is internal to the config service.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const GENERAL := TYPES.GENERAL
const ACT_KEYS := preload("res://mods/unfplap/shared/act_keys.gd")


static func declarations() -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []

	## The keycode the hand-built capture row stores; input/api.gd matches it to start
	## and end an act. The act never takes a dev key.
	out.append(TYPES.num("act_key", "controls.act_key",
		"Act Key", "Key that starts and ends the act.", GENERAL, "") \
		.with_range(1.0, float(ACT_KEYS.MAX_CODE - 1)).as_hidden())

	## Gates the act control card; every other HUD element is independent of it.
	out.append(TYPES.flag("act_controls", "features.act_controls", "Show controls",
		"Show the act's control list. Off keeps the cue and climax readouts.", GENERAL, ""))

	## Gates the cue and the separate Wants/You line; the hearts row and the close prompt
	## are drawn either way.
	out.append(TYPES.flag("hud_readouts", "features.hud_readouts", "Show HUD readouts",
		"Show the mood cue and Wants/You line. Hearts and the afterglow close prompt stay visible.", GENERAL, ""))

	## Moves the explicit bottom caption only in `POSING_IN`, `ACTIVE` and `CLIMAX`;
	## the HUD re-reads it on every settings edit and afterglow returns it to the bottom.
	out.append(TYPES.flag("captions_on_top", "features.captions_on_top",
		"Move captions to top",
		"Move the explicit bottom dialogue caption to the top during an act. Overhead and auto captions are unchanged.", GENERAL, ""))

	## Silences the Ponese voice for one act in the audio sink; her generated text
	## still reaches the caption.
	out.append(TYPES.flag("mute_ponese_audio", "features.mute_ponese_audio",
		"Mute Ponese",
		"Keep the act's generated text but silence the Ponese voice for that act.", GENERAL, ""))

	## Chooses the pack's hand-smack take over the game's native flank smack outside
	## an act; the in-act impact audio is separate.
	out.append(TYPES.flag("pack_smack_sound", "features.pack_smack_sound",
		"Use pack smack sound",
		"Use the mod's own hand-smack audio for regular flank smacks outside an act.", GENERAL, ""))

	## Caps her climaxes per act; the HUD reads it for the `❤ N/limit` row and zero
	## shows the unlimited form.
	out.append(TYPES.num("max_pony_climaxes", "thrust.max_pony_climaxes",
		"Climax limit", "How many times a mare can climax in one act. 0 is unlimited.", GENERAL, "") \
		.with_step(1.0).with_range(0.0, 20.0))

	## Converts mouse travel into stroke depth; his shaft length is one stroke, so the
	## same value feels shorter on a longer part.
	out.append(TYPES.num("pixels_per_cm", "thrust.pixels_per_cm",
		"Mouse sensitivity",
		"Mouse travel for each centimetre the cock moves. A full stroke is his shaft length, so a "
		+ "longer part needs proportionally more travel.", GENERAL, "") \
		.with_unit("px per cm").with_step(10.0).with_range(20.0, 400.0))

	## Chooses which mouse direction deepens the thrust; the act reads it from its snapshot.
	out.append(TYPES.choice("orientation", "thrust.orientation", ["up", "down"],
		["Mouse Up", "Mouse Down"], "Thrust direction",
		"Which mouse direction deepens the thrust.", GENERAL, ""))

	## Gates the footstool requirement in the standing pose; the shop and house drops
	## supply the `goods:footstool` stacks it spends.
	out.append(TYPES.flag("standing_stool", "features.standing_stool",
		"Enable footstool",
		"A mare much taller than Anon needs a footstool for the standing act. Find one in a house or buy one at the shop.", GENERAL, ""))

	## During an act every key but the act's own is consumed and its pressed state cleared, so
	## even raw-key pollers see nothing.
	out.append(TYPES.flag("act_input_shield", "features.act_input_shield",
		"Block other mods' hotkeys during act", "", GENERAL, ""))

	## Reveals every tab's Debug block and turns debug rows unclamped; the settings page reads
	## it live on the same edit.
	out.append(TYPES.flag("debug_mode", "debug_mode", "Enable debug", "", GENERAL, ""))

	## Top of the starting automatic band; the act's hold-X layer moves the same value live,
	## so this row only sets where an act begins.
	out.append(TYPES.num("max_depth", "auto_thrust.max_depth", "Auto max depth",
		"Starting auto-thrust peak depth. Mouse up/down sets it during an act.",
		GENERAL, "Auto Thrust") \
		.with_unit("%").with_step(5.0).with_scale(100.0).with_range(0.2, 1.0))

	## Bottom of the starting automatic band; the live layer keeps the band at least 18 % wide
	## so every stroke still counts.
	out.append(TYPES.num("min_depth", "auto_thrust.min_depth", "Auto min depth",
		"Starting auto-thrust bottom depth. Hold X then Q/A sets it during an act; the band stays at "
		+ "least 18 % wide so every stroke still counts.", GENERAL, "Auto Thrust") \
		.with_unit("%").with_step(5.0).with_scale(100.0).with_range(0.0, 0.82))

	## Starting automatic strokes per second; the mouse wheel retunes the live value during an
	## act without writing this row back.
	out.append(TYPES.num("pace", "auto_thrust.pace", "Auto pace",
		"Starting auto-thrust pace in thrusts per second. The mouse wheel changes it during an act.",
		GENERAL, "Auto Thrust") \
		.with_unit("/s").with_step(0.25).with_range(1.0, 3.75))

	## The easing each automatic stroke follows, by waveform name; the act's hold-X layer can
	## change it live for that act.
	out.append(TYPES.choice("curve", "auto_thrust.curve",
		["cosine", "thrust", "tease", "saw", "hold"],
		["Normal", "Thrust", "Tease", "Saw", "Hold"],
		"Auto shape",
		"Shape of every automatic stroke. Normal is the symmetric ease; Thrust drives in fast and out "
		+ "slow, Tease the other way; Saw has no easing; Hold pauses at full depth.",
		GENERAL, "Auto Thrust"))

	## Enables the profiler in `shared/perf.gd`; off means it reads no clock at all.
	out.append(TYPES.flag("debug_perf", "debug_perf", "Print perf logs",
		"Print the per-second performance block: the timed chunks as one tree, in an act and out of one alike. Requires Enable debug.", GENERAL, "") \
		.as_debug())

	## Picks the climax face; `auto` scores the act in `face/` and chooses between the three
	## authored expressions.
	out.append(TYPES.choice("climax_mode", "presentation.act.climax_mode",
		["auto", "fluster", "ooo", "wide"],
		["Act quality", "Flustered", "Round mouth", "Wide-eyed"],
		"Climax face",
		"Auto picks her climax expression from how the act is going: flustered for a warm, well-matched act, round-mouthed for a good physical act, wide-eyed for a poor or mismatched one.",
		GENERAL, "Act face").as_debug())

	## Chooses whether act blush ramps with her readiness or starts full on the first frame;
	## the face module re-reads it on a settings edit.
	out.append(TYPES.flag("blush_arc", "features.blush_arc", "Ramp act blush",
		"Ramp the act blush with her readiness instead of full blush from the first frame.",
		GENERAL, "Act face").as_debug())

	## Prints each act face change with the climax score and the blush/fluster values; it needs
	## Enable debug to be visible.
	out.append(TYPES.flag("face_debug", "features.face_debug", "Print face changes",
		"Print every act face change, the climax quality score and the blush/fluster values. Requires Enable debug.",
		GENERAL, "Act face").as_debug())

	## How far the hips retreat between thrusts, as a multiple of the stroke; the act reads it
	## from its snapshot and a debug value is never clamped.
	out.append(TYPES.num("travel", "thrust.travel", "Hip back-off",
		"How far the hips retreat between thrusts.", GENERAL, "") \
		.with_unit("\u00d7").with_step(0.05).with_range(0.25, 2.0).as_debug())

	## Logs the caress path, surface source, hand mode and contact once per hand per act;
	## Enable debug gates the button that shows it.
	out.append(TYPES.flag("caress_debug", "features.caress_debug",
		"Print caress contact",
		"Log the caress path, surface source, hand mode and contact once per hand per act.", GENERAL,
		"Caress").as_debug())

	## Palm-centre distance from her coat in both base poses, scaled by Anon's height;
	## negative presses the palm into the coat.
	out.append(TYPES.num("hover_m", "caress.hover_m", "Palm hover",
		"Palm-centre distance from her coat in both poses, in centimetres. Positive raises it, negative presses it into the coat.",
		GENERAL, "Caress").with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Regions the smack's hull contact query skips.
	out.append(TYPES.list("ignore", "caress.ignore",
		["tail", "mane", "wing", "leg"], "Ignore body parts",
		"Regions the smack's hull contact query skips.", GENERAL, "Caress").as_debug())

	## Caps how fast the palm normal may turn between ticks; zero disables the temporal clamp.
	out.append(TYPES.num("normal_deg_s", "caress.normal_deg_s",
		"Normal turn",
		"Maximum palm normal turn rate. 0 disables the temporal normal clamp.",
		GENERAL, "Caress").with_unit("°/s").with_step(10.0).as_debug())

	## Low-pass rate for the contact snap correction; zero keeps the exact contact.
	out.append(TYPES.num("contact_smooth", "caress.contact_smooth",
		"Contact smooth",
		"Low-pass rate for the contact snap correction. 0 keeps the exact contact; the intended oval motion is never delayed.",
		GENERAL, "Caress").with_unit("/s").with_step(1.0).as_debug())

	## Radius of the caress oval along the body; scaled with Anon's height like the other
	## offsets.
	out.append(TYPES.num("oval_across_m", "caress.oval_across_m",
		"Oval across", "Caress stroke length along the body.", GENERAL, "Caress") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Radius of the caress oval vertically; with Oval across it defines the stroke the hand
	## traces.
	out.append(TYPES.num("oval_up_m", "caress.oval_up_m",
		"Oval up", "Caress stroke height.", GENERAL, "Caress") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Caress hand scale at the Canon preset; one row per body preset.
	out.append(TYPES.num("canon", "caress.palm_scale.canon",
		"Palm scale (Canon)", "Caress hand scale for Canon-size Anon.", GENERAL, "Caress") \
		.with_unit("×").with_step(0.01).as_debug())

	## Scale of the caress hand at the Hoers preset.
	out.append(TYPES.num("hoers", "caress.palm_scale.hoers",
		"Palm scale (Hoers)", "Caress hand scale for the Hoers size.", GENERAL, "Caress") \
		.with_unit("×").with_step(0.01).as_debug())

	## Scale of the caress hand at the mounting preset.
	out.append(TYPES.num("mounting", "caress.palm_scale.mounting",
		"Palm scale (Mounting)", "Caress hand scale for mounting size.", GENERAL, "Caress") \
		.with_unit("×").with_step(0.01).as_debug())

	## Scale of the caress hand at the same-height preset; the caress offsets are also
	## multiplied by her height scale there.
	out.append(TYPES.num("same_height", "caress.palm_scale.same height",
		"Palm scale (Same height)", "Caress hand scale at Anon's own height.", GENERAL, "Caress") \
		.with_unit("×").with_step(0.01).as_debug())

	## Vertical dip of the act camera on the inward stroke; it follows the filtered thrust
	## speed, not depth, with one critically damped response.
	out.append(TYPES.num("bob", "camera_thrust.bob", "Bob",
		"Vertical camera dip on the inward stroke.", GENERAL, "Camera") \
		.with_unit("%").with_step(5.0).with_scale(100.0).with_range(0.0, 1.0).as_debug())

	## Forward travel of the act camera on the inward stroke; same filtered-speed response as
	## Bob.
	out.append(TYPES.num("surge", "camera_thrust.surge", "Surge",
		"Forward camera travel on the inward stroke.", GENERAL, "Camera") \
		.with_unit("%").with_step(5.0).with_scale(100.0).with_range(0.0, 1.0).as_debug())

	## The slow breathing drift of the idle camera; off holds the view still while he is not
	## leaning.
	out.append(TYPES.flag("idle_camera_sway", "features.idle_camera_sway",
		"Sway the idle camera", "Add a slow sway when you are not leaning.", GENERAL, "Camera") \
		.as_debug())

	## How long a base cue must hold before it can be spoken; the act start carries it into
	## the cue scheduler.
	out.append(TYPES.num("base_stable_seconds", "cues.base_stable_seconds",
		"Base stability", "How long a base cue must hold before it can be spoken.", GENERAL,
		"Talk & cues") \
		.with_unit("s").with_step(0.1).as_debug())

	## Minimum time between two demand lines the scheduler may raise.
	out.append(TYPES.num("demand_gap_seconds", "cues.demand_gap_seconds",
		"Demand gap", "Minimum time between demand lines.", GENERAL, "Talk & cues") \
		.with_unit("s").with_step(0.5).as_debug())

	## How long the same demand text stays locked out after it is spoken.
	out.append(TYPES.num("demand_repeat_seconds", "cues.demand_repeat_seconds", "Demand repeat", "How long the same demand text is locked out.", GENERAL, "Talk & cues") \
		.with_unit("s").with_step(0.5).as_debug())

	## A queued cue older than this is dropped before audio; it guards the queue when
	## speech runs late.
	out.append(TYPES.num("max_age_seconds", "cues.max_age_seconds",
		"Cue max age", "Drop a queued cue that has not reached audio by this age.", GENERAL,
		"Talk & cues") \
		.with_unit("s").with_step(0.5).as_debug())

	## How long a touch or talk cue replaces the base cue before the base returns.
	out.append(TYPES.num("override_seconds", "cues.override_seconds",
		"Override lifetime", "How long a touch or talk cue replaces the base cue.", GENERAL,
		"Talk & cues") \
		.with_unit("s").with_step(0.5).as_debug())

	## How long a touch or talk cue must hold before it can replace the base cue.
	out.append(TYPES.num("override_stable_seconds",
		"cues.override_stable_seconds", "Override stability",
		"How long a touch or talk cue must hold before it can be spoken.", GENERAL, "Talk & cues") \
		.with_unit("s").with_step(0.1).as_debug())

	## How long a disliked input keeps the overwhelmed cue on her face and in her voice.
	out.append(TYPES.num("overwhelmed_seconds", "cues.overwhelmed_seconds",
		"Overwhelmed cue", "How long a disliked input keeps the overwhelmed cue.", GENERAL,
		"Talk & cues") \
		.with_unit("s").with_step(0.1).as_debug())

	## A queued reaction older than this is dropped before audio; reactions come from the
	## integrations bridge rather than the cue path.
	out.append(TYPES.num("reaction_max_age_seconds",
		"cues.reaction_max_age_seconds", "Reaction max age",
		"Drop a queued reaction that has not reached audio by this age.", GENERAL, "Talk & cues") \
		.with_unit("s").with_step(0.5).as_debug())

	## How long the line slot stays reserved after speech stops, so the next line cannot
	## start on top of the tail.
	out.append(TYPES.num("release_hold_seconds", "cues.release_hold_seconds",
		"Release hold", "Keep the line slot reserved after speech stops.", GENERAL, "Talk & cues") \
		.with_unit("s").with_step(0.1).as_debug())

	## Minimum time between any two generated act lines; the snapshot carries it into the
	## utterance scheduler.
	out.append(TYPES.num("utterance_gap_seconds", "cues.utterance_gap_seconds", "Line gap", "Minimum time between any two generated act lines.", GENERAL, "Talk & cues") \
		.with_unit("s").with_step(0.5).as_debug())

	## How long a liked touch or talk keeps her receptive, so thrusts land harder.
	out.append(TYPES.num("receptive_seconds", "talk.receptive_seconds",
		"Receptive window", "How long a liked touch or talk makes thrusts land harder.", GENERAL,
		"Talk & cues") \
		.with_unit("s").with_step(0.5).as_debug())

	## Minimum time between two talk readiness chunks; the readiness pass reads it, not the
	## cue scheduler.
	out.append(TYPES.num("talk_cooldown_seconds", "talk.talk_cooldown_seconds", "Talk cooldown", "Minimum time between talk readiness chunks.", GENERAL, "Talk & cues") \
		.with_unit("s").with_step(0.1).as_debug())

	## Minimum time between two touch readiness chunks.
	out.append(TYPES.num("touch_cooldown_seconds",
		"talk.touch_cooldown_seconds", "Touch cooldown",
		"Minimum time between touch readiness chunks.", GENERAL, "Talk & cues") \
		.with_unit("s").with_step(0.1).as_debug())

	## Moves the wobble centre back from the hind-femur midpoint, toward the dock.
	out.append(TYPES.num("center_back_m", "jiggle.center_back_m", "Center back",
		"Backward center from the hind-femur midpoint; raise it to move the wobble toward the dock.",
		GENERAL, "Thrust jiggle") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Moves the wobble centre up the rump from the hind-femur midpoint.
	out.append(TYPES.num("center_height_m", "jiggle.center_height_m",
		"Center height",
		"Taller center above the hind-femur midpoint; raise it to move the wobble up the rump.",
		GENERAL, "Thrust jiggle") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## How much the thrust wobbles the rump; the jiggle pass reads it per stroke.
	out.append(TYPES.num("intensity", "jiggle.intensity", "Intensity",
		"Thrust amount of the rump wobble.", GENERAL, "Thrust jiggle") \
		.with_unit("×").with_step(0.05).as_debug())

	## How far the wobble reaches across the flank.
	out.append(TYPES.num("radius", "jiggle.radius", "Radius",
		"Spread of the rump wobble across the flank.", GENERAL, "Thrust jiggle") \
		.with_unit("cm").with_step(1.0).with_scale(100.0).as_debug())

	## How much an act smack wobbles the rump, kept apart from the thrust amount.
	out.append(TYPES.num("smack_intensity", "jiggle.smack_intensity",
		"Smack intensity", "Act-smack amount of the rump wobble.", GENERAL, "Thrust jiggle") \
		.with_unit("×").with_step(0.05).as_debug())
	return out
