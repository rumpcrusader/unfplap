extends RefCounted
## The Poses tab's declarations, in panel order. A declaration's position here is its
## position on the page; the catalogue is internal to the config service.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const POSES := TYPES.POSES
const MISSIONARY_SIZES: Array[String] = ["canon", "mounting", "same height", "hoers"]
const MISSIONARY_SIZE_LABELS: Array[String] = ["Canon", "JRHNBR", "Same height", "Hoers"]
const MISSIONARY_SIZE_GROUP := TYPES.MISSIONARY_SIZE_GROUP


static func declarations() -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []

	## Enables the N turn for oral in the standing pose; the option is known to be buggy and
	## turning it off removes the control from the act card.
	out.append(TYPES.flag("anatomy_oral", "features.anatomy_oral", "Enable Oral",
		"Let N turn her round for oral in the standing pose. (buggy)", POSES, ""))

	## Enables the V switch between the front and the anal cup; off removes that control from
	## the act card.
	out.append(TYPES.flag("anatomy_holes", "features.anatomy_holes", "Enable Anal",
		"Let V switch between the front and the anal cup.", POSES, ""))

	## Blends Anon's body scale toward hers in missionary; zero keeps him human-sized and one
	## scales him fully with her.
	out.append(TYPES.num("anon_size_match",
		"presentation.missionary.anon_size_match",
		"Anon size match",
		"How much Anon's body scales with the pony in missionary. 0 keeps him human-sized; 1 scales him with her.",
		POSES, "Missionary").with_range(0.0, 1.0).with_step(0.01).with_slider().as_debug())

	## Missionary-only: the whole vulva takes her outer skin tone.
	out.append(TYPES.flag("disable_fold_coloring",
		"presentation.missionary.disable_fold_coloring",
		"Hack: Disable fold coloring",
		"Draw the whole vulva in her outer skin color during the missionary act; the pink folds and clitoris colors are off.",
		POSES, "Missionary").as_debug())

	## Turns the act camera freely and stops the mouse driving thrust, so a pose can be
	## inspected; it does not pause the act.
	out.append(TYPES.flag("free_look", "presentation.missionary.free_look",
		"Use free look",
		"Turn the act shot where it stands, so the pose can be inspected. The mouse stops driving thrust.",
		POSES, "Missionary").as_debug())

	## Face-sit-only sit travel: how far she sinks onto his mouth at full depth.
	out.append(TYPES.num("facesit_sit_mm", "presentation.missionary.facesit_sit_mm",
		"Face-sit sit",
		"How far she sits down onto his mouth at full thrust.",
		POSES, "Missionary").with_unit("mm").with_step(1.0).as_debug())

	## Chooses which preset the six geometry rows below edit; the act always reads the pony
	## size the game is set to, not this row.
	out.append(TYPES.choice("size_group", "presentation.missionary.size_group",
		MISSIONARY_SIZES, MISSIONARY_SIZE_LABELS, "Size",
		"The pony size these missionary values are for.", POSES, MISSIONARY_SIZE_GROUP).as_debug())

	## Missionary-only vulva lift for the Canon preset; it applies while the act runs and
	## nowhere else.
	out.append(TYPES.num("vulva_shift_mm_canon",
		"presentation.missionary.size.canon.vulva_shift_mm", "Vulva shift",
		"Raise or lower the vulva mesh only while the missionary act runs. Signed, unclamped millimetres.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(1.0).as_debug())

	## Missionary-only vulva lift for the mounting preset.
	out.append(TYPES.num("vulva_shift_mm_mounting",
		"presentation.missionary.size.mounting.vulva_shift_mm", "Vulva shift",
		"Raise or lower the vulva mesh only while the missionary act runs. Signed, unclamped millimetres.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(1.0).as_debug())

	## Missionary-only vulva lift for the same-height preset.
	out.append(TYPES.num("vulva_shift_mm_same_height",
		"presentation.missionary.size.same height.vulva_shift_mm", "Vulva shift",
		"Raise or lower the vulva mesh only while the missionary act runs. Signed, unclamped millimetres.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(1.0).as_debug())

	## Missionary-only vulva lift for the Hoers preset.
	out.append(TYPES.num("vulva_shift_mm_hoers",
		"presentation.missionary.size.hoers.vulva_shift_mm", "Vulva shift",
		"Raise or lower the vulva mesh only while the missionary act runs. Signed, unclamped millimetres.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(1.0).as_debug())

	## Missionary-only vulva tilt for the Canon preset, in signed degrees.
	out.append(TYPES.num("vulva_pitch_deg_canon",
		"presentation.missionary.size.canon.vulva_pitch_deg", "Vulva pitch",
		"Tilt the vulva mesh only while the missionary act runs. Signed, unclamped degrees.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("°").with_step(0.5).as_debug())

	## Missionary-only vulva tilt for the mounting preset, in signed degrees.
	out.append(TYPES.num("vulva_pitch_deg_mounting",
		"presentation.missionary.size.mounting.vulva_pitch_deg", "Vulva pitch",
		"Tilt the vulva mesh only while the missionary act runs. Signed, unclamped degrees.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("°").with_step(0.5).as_debug())

	## Missionary-only vulva tilt for the same-height preset, in signed degrees.
	out.append(TYPES.num("vulva_pitch_deg_same_height",
		"presentation.missionary.size.same height.vulva_pitch_deg", "Vulva pitch",
		"Tilt the vulva mesh only while the missionary act runs. Signed, unclamped degrees.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("°").with_step(0.5).as_debug())

	## Missionary-only vulva tilt for the Hoers preset, in signed degrees.
	out.append(TYPES.num("vulva_pitch_deg_hoers",
		"presentation.missionary.size.hoers.vulva_pitch_deg", "Vulva pitch",
		"Tilt the vulva mesh only while the missionary act runs. Signed, unclamped degrees.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("°").with_step(0.5).as_debug())

	## Missionary-only vulva travel at full depth for the Canon preset; it eases in after 20 %
	## depth.
	out.append(TYPES.num("vulva_depth_shift_mm_canon",
		"presentation.missionary.size.canon.vulva_depth_shift_mm", "Vulva depth shift",
		"Move the vulva vertically with the thrust: millimetres at 100% depth, easing in after 20%. Negative pushes it down.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(0.5).as_debug())

	## Missionary-only vulva travel at full depth for the mounting preset.
	out.append(TYPES.num("vulva_depth_shift_mm_mounting",
		"presentation.missionary.size.mounting.vulva_depth_shift_mm", "Vulva depth shift",
		"Move the vulva vertically with the thrust: millimetres at 100% depth, easing in after 20%. Negative pushes it down.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(0.5).as_debug())

	## Missionary-only vulva travel at full depth for the same-height preset.
	out.append(TYPES.num("vulva_depth_shift_mm_same_height",
		"presentation.missionary.size.same height.vulva_depth_shift_mm", "Vulva depth shift",
		"Move the vulva vertically with the thrust: millimetres at 100% depth, easing in after 20%. Negative pushes it down.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(0.5).as_debug())

	## Missionary-only vulva travel at full depth for the Hoers preset.
	out.append(TYPES.num("vulva_depth_shift_mm_hoers",
		"presentation.missionary.size.hoers.vulva_depth_shift_mm", "Vulva depth shift",
		"Move the vulva vertically with the thrust: millimetres at 100% depth, easing in after 20%. Negative pushes it down.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(0.5).as_debug())

	## Missionary-only cock-to-lip pad for the Canon preset, added on top of the global Vulva
	## hug.
	out.append(TYPES.num("missionary_vulva_hug_mm_canon",
		"presentation.missionary.size.canon.vulva_hug_mm", "Hack: Vulva hug",
		"Missionary-only pad between the cock and the vulva lips. Positive opens, negative grips; unclamped millimetres.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(0.5).as_debug())

	## Missionary-only cock-to-lip pad for the mounting preset.
	out.append(TYPES.num("missionary_vulva_hug_mm_mounting",
		"presentation.missionary.size.mounting.vulva_hug_mm", "Hack: Vulva hug",
		"Missionary-only pad between the cock and the vulva lips. Positive opens, negative grips; unclamped millimetres.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(0.5).as_debug())

	## Missionary-only cock-to-lip pad for the same-height preset.
	out.append(TYPES.num("missionary_vulva_hug_mm_same_height",
		"presentation.missionary.size.same height.vulva_hug_mm", "Hack: Vulva hug",
		"Missionary-only pad between the cock and the vulva lips. Positive opens, negative grips; unclamped millimetres.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(0.5).as_debug())

	## Missionary-only cock-to-lip pad for the Hoers preset.
	out.append(TYPES.num("missionary_vulva_hug_mm_hoers",
		"presentation.missionary.size.hoers.vulva_hug_mm", "Hack: Vulva hug",
		"Missionary-only pad between the cock and the vulva lips. Positive opens, negative grips; unclamped millimetres.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(0.5).as_debug())

	## Camera clearance outside her live skull and muzzle for the Canon preset; zero turns the
	## guard off.
	out.append(TYPES.num("head_clearance_mm_canon",
		"presentation.missionary.size.canon.head_clearance_mm", "Head clearance",
		"Keep the act camera this far outside her live skull and muzzle. Unclamped millimetres; 0 turns the guard off.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(1.0).as_debug())

	## Camera clearance outside her live skull and muzzle for the mounting preset.
	out.append(TYPES.num("head_clearance_mm_mounting",
		"presentation.missionary.size.mounting.head_clearance_mm", "Head clearance",
		"Keep the act camera this far outside her live skull and muzzle. Unclamped millimetres; 0 turns the guard off.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(1.0).as_debug())

	## Camera clearance outside her live skull and muzzle for the same-height preset.
	out.append(TYPES.num("head_clearance_mm_same_height",
		"presentation.missionary.size.same height.head_clearance_mm", "Head clearance",
		"Keep the act camera this far outside her live skull and muzzle. Unclamped millimetres; 0 turns the guard off.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(1.0).as_debug())

	## Camera clearance outside her live skull and muzzle for the Hoers preset.
	out.append(TYPES.num("head_clearance_mm_hoers",
		"presentation.missionary.size.hoers.head_clearance_mm", "Head clearance",
		"Keep the act camera this far outside her live skull and muzzle. Unclamped millimetres; 0 turns the guard off.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(1.0).as_debug())

	## Where she looks at Anon in the act for the Canon preset; signed millimetres.
	out.append(TYPES.num("gaze_offset_mm_canon",
		"presentation.missionary.size.canon.gaze_offset_mm", "Gaze height",
		"Raise or lower where she looks at Anon during the act. Positive looks higher, negative lower; unclamped millimetres.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(1.0).as_debug())

	## Where she looks at Anon in the act for the mounting preset.
	out.append(TYPES.num("gaze_offset_mm_mounting",
		"presentation.missionary.size.mounting.gaze_offset_mm", "Gaze height",
		"Raise or lower where she looks at Anon during the act. Positive looks higher, negative lower; unclamped millimetres.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(1.0).as_debug())

	## Where she looks at Anon in the act for the same-height preset.
	out.append(TYPES.num("gaze_offset_mm_same_height",
		"presentation.missionary.size.same height.gaze_offset_mm", "Gaze height",
		"Raise or lower where she looks at Anon during the act. Positive looks higher, negative lower; unclamped millimetres.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(1.0).as_debug())

	## Where she looks at Anon in the act for the Hoers preset.
	out.append(TYPES.num("gaze_offset_mm_hoers",
		"presentation.missionary.size.hoers.gaze_offset_mm", "Gaze height",
		"Raise or lower where she looks at Anon during the act. Positive looks higher, negative lower; unclamped millimetres.",
		POSES, MISSIONARY_SIZE_GROUP).with_unit("mm").with_step(1.0).as_debug())

	## Head lift at the chin in the standing bake; poses/api.gd reads it when it builds the
	## standing frame.
	out.append(TYPES.num("chin_up_deg", "presentation.standing.chin_up_deg",
		"Chin up", "Standing head lift at the chin.", POSES, "Standing") \
		.with_unit("°").with_step(1.0).as_debug())

	## Neck reach down and forward in the standing bake, read with Chin up.
	out.append(TYPES.num("neck_down_deg", "presentation.standing.neck_down_deg",
		"Neck down", "Standing neck reach down/forward.", POSES, "Standing") \
		.with_unit("°").with_step(1.0).as_debug())

	## How far the standing bake lifts the tail; it pairs with Tail aside and applies to the
	## baked pose, not per frame.
	out.append(TYPES.num("tail_pitch_deg", "presentation.standing.tail.pitch_deg",
		"Tail lift (pitch)", "How far the standing tail lifts up. Pairs with Tail aside.", POSES, "Standing") \
		.with_unit("°").with_step(1.0).with_range(0.0, 90.0).as_debug())

	## How far the standing bake sweeps the tail aside from her centreline.
	out.append(TYPES.num("yaw_deg", "presentation.standing.tail.yaw_deg",
		"Tail aside (yaw)", "How far the standing tail sweeps aside from her centreline.", POSES, "Standing") \
		.with_unit("°").with_step(1.0).with_range(0.0, 90.0).as_debug())

	## Scales Anon's whole standing body for the Canon pony size; one is his own eye.
	out.append(TYPES.num("standing_anon_canon", "presentation.standing.anon.canon",
		"Anon scale · canon",
		"Scale Anon's whole standing body for the Canon pony size; 1 is his own eye.",
		POSES, "Standing › Anon").with_unit("×").with_step(0.01).with_range(0.5, 1.5) \
		.as_debug())

	## Scales Anon's whole standing body for the JRHNBR pony size; one is his own eye.
	out.append(TYPES.num("standing_anon_mounting", "presentation.standing.anon.mounting",
		"Anon scale · JRHNBR",
		"Scale Anon's whole standing body for the JRHNBR pony size; 1 is his own eye.",
		POSES, "Standing › Anon").with_unit("×").with_step(0.01).with_range(0.5, 1.5) \
		.as_debug())

	## Scales Anon's whole standing body for the same-height pony size; one is his own eye.
	out.append(TYPES.num("standing_anon_same_height", "presentation.standing.anon.same height",
		"Anon scale · same height",
		"Scale Anon's whole standing body for the same-height pony size; 1 is his own eye.",
		POSES, "Standing › Anon").with_unit("×").with_step(0.01).with_range(0.5, 1.5) \
		.as_debug())

	## Scales Anon's whole standing body for the Hoers pony size; one is his own eye.
	out.append(TYPES.num("standing_anon_hoers", "presentation.standing.anon.hoers",
		"Anon scale · hoers",
		"Scale Anon's whole standing body for the Hoers pony size; 1 is his own eye.",
		POSES, "Standing › Anon").with_unit("×").with_step(0.01).with_range(0.5, 1.5) \
		.as_debug())

	## The same body scale for a presented royal body, whichever pony size the act uses.
	out.append(TYPES.num("standing_anon_royal", "presentation.standing.anon.royal",
		"Anon scale · royal",
		"Scale Anon's whole standing body on a presented royal body; 1 is his own eye.",
		POSES, "Standing › Anon").with_unit("×").with_step(0.01).with_range(0.5, 1.5) \
		.as_debug())

	## Flicks both ears on some thrusts; the standing motion module decides when.
	out.append(TYPES.flag("thrust_ear_twitch", "features.thrust_ear_twitch",
		"Twitch her ears", "Flick both ears on some thrusts.", POSES, "Standing › Motion") \
		.as_debug())

	## Slides Anon's view forward relative to his chest so his own body sits behind the act
	## camera.
	out.append(TYPES.num("camera_forward_m", "presentation.standing.camera_forward_m", "Camera forward",
		"Slide Anon's view forward relative to his chest so his own body sits behind the camera.",
		POSES, "Standing › Motion") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Tilts Anon's standing view; positive looks up, and the value is read when the act
	## starts.
	out.append(TYPES.num("camera_pitch_deg", "presentation.standing.camera_pitch_deg", "Camera pitch", "Tilt Anon's standing view up or down; positive looks up.", POSES,
		"Standing › Motion") \
		.with_unit("°").with_step(0.5).as_debug())

	## Moves Anon closer or farther when a standing act starts, on top of the measured reach
	## gap.
	out.append(TYPES.num("gap_offset_m", "presentation.standing.gap_offset_m",
		"Gap offset", "Move Anon closer (negative) or farther (positive) when a standing act starts.",
		POSES, "Standing › Motion") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## The reach gap above which the act spends footstools; stool/api.gd compares it with
	## the live hoof and part heights.
	out.append(TYPES.num("stool_gap_m", "presentation.standing.stool_gap_m",
		"Stool gap",
		"Vertical gap between her bits and Anon's that needs a footstool. 20 cm by default.",
		POSES, "Standing › Motion") \
		.with_unit("cm").with_step(5.0).with_scale(100.0).as_debug())

	## Height each placed footstool adds; the act stacks enough to cover the gap and the shop
	## drop decides how many are carryable.
	out.append(TYPES.num("stool_height_m", "presentation.standing.stool_height_m",
		"Stool height",
		"Height each placed footstool adds. The act stacks enough footstools to cover the gap.",
		POSES, "Standing › Motion") \
		.with_unit("cm").with_step(5.0).with_scale(100.0).as_debug())

	## How fast a look-back glance eases in and out; it scales the standing camera blend.
	out.append(TYPES.num("glance_back_speed",
		"presentation.standing.glance_back_speed", "Glance-back speed",
		"How fast a look-back glance eases in and out.", POSES, "Standing › Motion") \
		.with_unit("×").with_step(0.05).with_range(0.25, 3.0).as_debug())

	## Hinges his upper body at the hips; the pose reads its typed setting.
	out.append(TYPES.num("torso_angle_deg", "presentation.standing.torso_angle_deg", "Anon torso lean",
		"Hinge Anon's upper body forward over her; the lower body stays planted.", POSES,
		"Standing › Motion") \
		.with_unit("°").with_step(1.0).as_debug())

	## Over-the-shoulder yaw toward her at the kiss; the camera reads the block while the kiss runs.
	out.append(TYPES.num("camera_yaw_deg", "presentation.standing.kiss.camera_yaw_deg", "Kiss camera yaw", "Over-the-shoulder yaw toward her at the kiss.", POSES,
		"Standing › Kiss") \
		.with_unit("°").with_step(1.0).as_debug())

	## How far he drops over her at the kiss; the camera eases the drop with the kiss amount.
	out.append(TYPES.num("lean_drop", "presentation.standing.kiss.lean_drop",
		"Kiss lean drop", "How far he drops over her at the kiss.", POSES, "Standing › Kiss") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Forward lean he takes at the kiss, on top of the bed-family constants.
	out.append(TYPES.num("lean_forward", "presentation.standing.kiss.lean_forward",
		"Kiss forward lean", "Forward kiss lean.", POSES, "Standing › Kiss") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Sideways kiss lean toward the shoulder side; the bed family uses its own constant instead.
	out.append(TYPES.num("lean_side", "presentation.standing.kiss.lean_side",
		"Kiss side lean", "Sideways kiss lean toward the shoulder side.", POSES, "Standing › Kiss") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Drop of Anon's mouth target at the kiss, in his body's frame.
	out.append(TYPES.num("mouth_drop", "presentation.standing.kiss.mouth_drop",
		"Kiss mouth down", "Anon's mouth target drop at the kiss.", POSES, "Standing › Kiss") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Forward offset of Anon's mouth target at the kiss.
	out.append(TYPES.num("mouth_forward", "presentation.standing.kiss.mouth_forward", "Kiss mouth forward", "Anon's mouth target forward at the kiss.", POSES,
		"Standing › Kiss") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Sideways offset of Anon's mouth target at the kiss.
	out.append(TYPES.num("mouth_right", "presentation.standing.kiss.mouth_right",
		"Kiss mouth right", "Anon's mouth target sideways at the kiss.", POSES, "Standing › Kiss") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Moves the smack contact up or down her cheek; negative goes lower.
	out.append(TYPES.num("height_m", "presentation.standing.smack.height_m", "Height",
		"Move the target up or down the cheek.", POSES, "Standing › Smack") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Moves the smack contact toward her rump.
	out.append(TYPES.num("hind_m", "presentation.standing.smack.hind_m", "Hind offset",
		"Move the target toward her rump.", POSES, "Standing › Smack") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Pitches the raised palm down from the contact basis at the top of the wind-up.
	out.append(TYPES.num("smack_pitch_deg", "presentation.standing.smack.pitch_deg", "Palm pitch", "Pitch the raised palm down from the contact basis.", POSES,
		"Standing › Smack") \
		.with_unit("°").with_step(1.0).as_debug())

	## Hand lift at the top of the wind-up, scaled by the hand's smack body scale.
	out.append(TYPES.num("raise_m", "presentation.standing.smack.raise_m", "Max raise",
		"Hand lift at the top of the wind-up.", POSES, "Standing › Smack") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Speed of the wind-up in metres per second; the return uses its own value.
	out.append(TYPES.num("raise_speed", "presentation.standing.smack.raise_speed",
		"Raise speed", "Wind-up speed in metres per second.", POSES, "Standing › Smack") \
		.with_unit("m/s").with_step(0.1).as_debug())

	## Speed of the strike in metres per second.
	out.append(TYPES.num("return_speed", "presentation.standing.smack.return_speed",
		"Return speed", "Strike speed in metres per second.", POSES, "Standing › Smack") \
		.with_unit("m/s").with_step(0.1).as_debug())

	## Pelvis pitch the cowgirl ride reaches at full depth.
	out.append(TYPES.num("ride_pitch_deg", "presentation.cowgirl.ride_pitch_deg",
		"Pelvis pitch", "Pitch her pelvis at full depth.", POSES, "Cowgirl") \
		.with_unit("°").with_step(0.5).with_range(-30.0, 30.0).as_debug())

	## Upper-body rise the cowgirl ride reaches at full depth; it never moves her opening.
	out.append(TYPES.num("ride_torso_m", "presentation.cowgirl.ride_torso_m",
		"Torso bob", "Small upper-body rise at full depth; it does not move the opening.",
		POSES, "Cowgirl") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## How softly the cowgirl ride eases her seat toward its depth target.
	out.append(TYPES.num("ride_smoothing_s", "presentation.cowgirl.ride_smoothing_s",
		"Ride smoothing", "How softly her seat follows the stroke.", POSES, "Cowgirl") \
		.with_unit("s").with_step(0.01).with_range(0.01, 0.5).as_debug())

	## Whether the ride holds her forehooves at their authored plant or lets them ride with the
	## moving chest. The hind hooves stay planted either way.
	out.append(TYPES.flag("cowgirl_pin_front_hooves", "presentation.cowgirl.pin_front_hooves",
		"Pin front hooves",
		"Keep her forehooves at their authored spots while she rides. Off lets the forelegs follow her chest.",
		POSES, "Cowgirl").as_debug())

	## Cowgirl-only vulva drop: a world-vertical shift of the anatomy shell while the ride runs.
	out.append(TYPES.num("cowgirl_vulva_drop_mm", "presentation.cowgirl.vulva_drop_mm",
		"Vulva drop",
		"Lower or raise the vulva mesh only while the cowgirl act runs. Signed, unclamped millimetres.",
		POSES, "Cowgirl") \
		.with_unit("mm").with_step(1.0).as_debug())

	## Cowgirl-only palm elevation: the fingers rest this far up from the horizontal.
	out.append(TYPES.num("cowgirl_palm_angle_deg", "presentation.cowgirl.palm_angle_deg",
		"Palm angle",
		"Angle of Anon's caress fingers away from the horizontal in the cowgirl pose.",
		POSES, "Cowgirl") \
		.with_unit("°").with_step(1.0).as_debug())

	## Cowgirl-only kiss reach: how far his head and neck move toward her mouth at a full kiss.
	out.append(TYPES.num("cowgirl_kiss_reach_cm", "presentation.cowgirl.kiss_reach_cm",
		"Kiss reach",
		"How far Anon's head and neck reach toward her mouth at a full kiss. Unclamped centimetres.",
		POSES, "Cowgirl") \
		.with_unit("cm").with_step(0.5).as_debug())

	## Cowgirl-only kiss lean: how far her torso leans toward his mouth at a full kiss. The gaze
	## re-aims the neck and head after the torso hinge, so all three lean together.
	out.append(TYPES.num("cowgirl_kiss_lean_deg", "presentation.cowgirl.kiss_lean_deg",
		"Kiss lean",
		"How far her torso leans toward Anon's mouth at a full kiss.",
		POSES, "Cowgirl") \
		.with_unit("°").with_step(1.0).with_range(0.0, 40.0).as_debug())

	## Cowgirl-only Anon pelvis lift: a constant upward travel of his pelvis while the pose holds.
	out.append(TYPES.num("cowgirl_anon_lift_mm", "presentation.cowgirl.anon_lift_mm",
		"Anon pelvis lift",
		"Raise Anon's pelvis by this much while the cowgirl pose holds. Zero leaves it still.",
		POSES, "Cowgirl") \
		.with_unit("mm").with_step(1.0).with_range(0.0, 100.0).as_debug())

	## Cowgirl-only cock tilt toward Anon's head, around its base.
	out.append(TYPES.num("cowgirl_cock_pitch_deg", "presentation.cowgirl.cock_pitch_deg",
		"Cock angle",
		"Tilt Anon's cock toward his head around its base in the cowgirl pose.",
		POSES, "Cowgirl").with_unit("°").with_step(1.0).with_range(-45.0, 45.0).as_debug())
	return out
