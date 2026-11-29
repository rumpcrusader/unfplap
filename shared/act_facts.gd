extends RefCounted
## The act's transitional value record: the values still written by the Act node and the camera
## rather than by the part that owns them. A part reads its owner through the act's context; this
## record is what is left of the old shared bag and shrinks as each owner takes its values back.
##
## One instance per act, rewritten in place, never allocated per frame. Moving a field out moves
## every consumer and test in the same commit.

# Session values.
var state := 0
var source := ""
## Seconds since the last real inward stroke; the integration activity gate reads it.

# Line and prompt values.
var event_id := ""
var pony_id := ""
var display_name := ""
var act_seconds := 0.0
var preferences: Dictionary = {}

# Size and camera values.
var size_name := ""
var size_scale := 1.0
var lean_size_scale := 1.0
var anon_height_scale := 1.0
var standing_lean_scale := 1.0
var player_eye_height := 0.0
var anon_torso_forward := 0.0
var anon_torso_drop := 0.0
var player_pony := false
var headset_view := false
var free_camera_active := false
var free_look_active := false
var camera_owned := false
var look_captured := false
var look_yaw := 0.0
var look_pitch := 0.0
var lean_forward := 0.0
var lean_side := 0.0
var lean_action_side := 0.0
var lean_view_forward := 0.0
var lean_view_side := 0.0
var lean_sway := 0.0
## The shot's forward lean plus the idle-breathing offset, and the camera's own lean.
var shot_lean_forward := 0.0
var lean := 0.0
var bob := 0.0
var back := 0.0
var back_target := 0.0
var forced_glance := ""
## The pose read model `poses/api.gd` fills and clears. Its `id`, profiles, live config and
## contact are the one pose source for the presentation modules.
var pose_view: Variant = null
var kiss_amount := 0.0
var kiss_active := false
var kiss_side := 0.0
## The kiss lean's live drop and travel, eased by the camera with the kiss amount.
var lean_drop_m := 0.0
var lean_distance_m := 0.0
## The pad the bed view keeps his head out of her skull and muzzle, in world metres.
var head_clearance := 0.0
var same_height_scale := 1.0
var palm_scale_factor := 1.0
var standing_sway_offset := Vector3.ZERO
## The act's bed node and the per-mare profile the presentation reads.
var bed: Variant = null
var profile: Dictionary = {}
## The physics delta the hand and reach easing uses, so a controller never asks the tree.
var physics_delta := 0.016

# HUD card values: filled once per rendered frame for the HUD module.
var max_pony_climaxes := 0
var cycle_heat := false
## The earned standing afterglow caress, which makes the `End` tint fully pink.
var hud_readouts := true
var hud_controls := true
## The act's one form-change hint, or "". It names the dialogue channel and no new control.
var form_hint := ""

# Scene handles the act owns. Presentation modules are scene adapters, so they receive the nodes
# they work on rather than reading the runtime's fields.
var pony: Variant = null
var camera: Camera3D = null
var viewport: Variant = null
## The act's Anon part handle, or null outside an act.

# The act's live anatomy opening and mouth, written by the anatomy stage.

