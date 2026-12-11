extends RefCounted
## The act's published snapshot: the act-level identity and time, the cue and HUD values, the pose
## read model and the live anatomy handle. The Act fills it once per rendered frame from the parts
## that own each value; the HUD card, the act's line channel and the history/dialogue readouts are
## its consumers.
##
## It is a snapshot, never storage: nothing outside the act writes it and no act part reads it back.
## One instance per act, rewritten in place, so publishing never allocates.

const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const Body := preload("res://mods/unfplap/body/body.gd")

# Identity and time.
## The Act's current state name: `Start`, `Progress`, `Afterglow` or `Finish(reason)`.
var state := "IDLE"
## The Progress phase: true during her climax window, false on the rest of the live act.
var climax := false
var event_id := ""
var pony_id := ""
var display_name := ""
var pony: Variant = null
## The act's stable body handle, the presentation reads a consumer may hold across the snapshot.
var body: Body = null
var act_seconds := 0.0
## The preference rows the line prompts read.
var preferences: Dictionary = {}

# The act's own stance for the card.
var cycle_heat := false
var max_pony_climaxes := 0
## The `features.hud_readouts` setting, which the card's readout rows follow.
var hud_readouts := true
## The form beat's hint; the handover owns it and keeps it empty on purpose.
var form_hint := ""

# Her cue and the touch/talk the line channel reads.
var cue := ""
var cue_override := false
var mood := ""
var pony_climaxes := 0
var last_intensity := ""
var last_pattern := ""
var last_touch := ""
var last_talk := ""
var thrust_pace := 0.0

# The card's close and auto rows.
var close_hint := ""
var close_earned := false
var auto_on := false
var auto_layer_open := false
var auto_min_depth := 0.0
var auto_max_depth := 0.0
var auto_pace := 0.0
var auto_shape := ""

# The anatomy rows the control card offers while each target is live.
var hole_ready := false
var oral_ready := false

# The live read models a consumer outside the act may hold.
var pose_view: POSE_VIEW = null
## The act's Anon anatomy handle, or null outside an act.
var anon: Variant = null
