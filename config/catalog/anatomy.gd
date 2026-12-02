extends RefCounted
## The Anatomy tab's declarations, in panel order. A declaration's position here is its
## position on the page; the catalogue is internal to the config service.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const ANATOMY := TYPES.ANATOMY


static func declarations() -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []

	## The one gate the anatomy pill reads: `never` detaches, `act` keeps her attached but shown
	## only while an act holds the mesh, `always` shows her whenever she is presented.
	out.append(TYPES.choice("anatomy_mode", "anatomy.anatomy_mode",
		["never", "act", "always"], ["Never", "During act only", "Always"], "Anatomy",
		"When to show it", ANATOMY, ""))

	## Hidden, coat-coloured or genitals; the seat and attach paths read it.
	out.append(TYPES.choice("dock_style", "anatomy.dock_style",
		["hide", "coat", "genitals"], ["Hide", "Coat", "Genitals"], "Dock colour",
		"", ANATOMY, "Mare"))

	## Draws the ventral midline strip.
	out.append(TYPES.flag("skin_strip", "anatomy.skin_strip",
		"Show ventral midline",
		"Skin strip between teats and vulva.", ANATOMY, "Mare"))

	## Draws her teats; their size is her per-mare Teat size preference, not this switch.
	out.append(TYPES.flag("teats", "anatomy.teats", "Show teats", "",
		ANATOMY, "Mare"))

	## Draws climax and idle droplets; it is separate from the idle heat discharge rows.
	out.append(TYPES.flag("anatomy_fluid", "features.anatomy_fluid", "Show fluids",
		"", ANATOMY, "Mare"))

	## Vertical placement of the vulva on her body; the shader and the mesh both read it on
	## the next appearance.
	out.append(TYPES.num("vulva_height", "anatomy.vulva_height",
		"Vulva height", "", ANATOMY, "Mare") \
		.with_unit("×").with_step(0.05).with_range(0.5, 1.5))

	## Scale of the visible ponut; the shapes, coat and controller all read it.
	out.append(TYPES.num("anal_scale", "anatomy.anal_scale",
		"Ponut scale", "", ANATOMY, "Mare") \
		.with_unit("×").with_step(0.05).with_range(0.5, 1.5))

	## Blends the anatomy skin toward a dark tone; `anatomy/appearance.gd` applies it.
	out.append(TYPES.num("skin_tone", "anatomy.skin_tone", "Skin tone",
		"0% - same color as mare's coat, 100% - dark", ANATOMY, "Mare") \
		.with_unit("%").with_step(1.0).with_scale(100.0).with_range(0.0, 1.0).with_slider())

	## Tint of the inner folds; it is applied per material build.
	out.append(TYPES.color("vulva_inner_color", "anatomy.vulva_inner_color", "Inner folds colour",
		"", ANATOMY, "Mare"))

	## Tint of the clitoris; the fold-colouring hack overrides both colours during
	## missionary.
	out.append(TYPES.color("clitoris_color", "anatomy.clitoris_color", "Clitoris colour",
		"", ANATOMY, "Mare"))

	## Patches the rig coat shader at runtime so the area under the vulva stays still and the
	## coat spreads; off leaves the game shader untouched.
	out.append(TYPES.flag("body_coat_deform", "features.body_coat_deform",
		"Body coat deform",
		"Patch the rig coat shader at runtime so the area under the vulva stays still and the coat spreads as the opening widens. Off leaves the game shader untouched.",
		ANATOMY, "").as_debug())

	## Whether the Placement actions in the Anatomy Debug block edit the global default or the
	## pointed mare; the pill above those actions draws it.
	out.append(TYPES.choice("edit_target", "anatomy.placement_target",
		["default", "mare"], ["Default", "Pointed mare"], "Placement target",
		"Choose whether the Placement actions change the global default or the pointed mare.",
		ANATOMY, "Placement").as_debug().as_hidden())

	## Model-space X of the anatomy mesh for a mare with no override; a provider or catalog row
	## wins first.
	out.append(TYPES.num("offset_x", "anatomy.placement.default.offset_x",
		"Default X", "Model-space placement used when a mare has no override.", ANATOMY, "Placement") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug().as_hidden())

	## Model-space Y of the anatomy mesh for a mare with no override.
	out.append(TYPES.num("offset_y", "anatomy.placement.default.offset_y",
		"Default Y", "Model-space placement used when a mare has no override.", ANATOMY, "Placement") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug().as_hidden())

	## Model-space Z of the anatomy mesh for a mare with no override.
	out.append(TYPES.num("offset_z", "anatomy.placement.default.offset_z",
		"Default Z", "Model-space placement used when a mare has no override.", ANATOMY, "Placement") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug().as_hidden())

	## Pitch of the anatomy mesh for a mare with no override.
	out.append(TYPES.num("pitch_deg", "anatomy.placement.default.pitch_deg",
		"Default pitch", "Pitch of the anatomy mesh when a mare has no override.", ANATOMY, "Placement") \
		.with_unit("°").with_step(1.0).as_debug().as_hidden())

	## Scale of the anatomy mesh for a mare with no override.
	out.append(TYPES.num("scale", "anatomy.placement.default.scale",
		"Default scale", "Scale of the anatomy mesh when a mare has no override.", ANATOMY, "Placement") \
		.with_unit("×").with_step(0.01).as_debug().as_hidden())

	## Vertical tail-seat offset for a mare with no override.
	out.append(TYPES.num("tail_y", "anatomy.placement.default.tail_y",
		"Default tail Y", "Vertical tail-seat offset when a mare has no override.", ANATOMY, "Placement") \
		.with_unit("mm").with_step(1.0).with_scale(1000.0).as_debug().as_hidden())

	## Forward/back tail-seat offset for a mare with no override.
	out.append(TYPES.num("tail_z", "anatomy.placement.default.tail_z",
		"Default tail Z", "Forward/back tail-seat offset when a mare has no override.", ANATOMY, "Placement") \
		.with_unit("mm").with_step(1.0).with_scale(1000.0).as_debug().as_hidden())

	## Dock distance trim for a mare with no override; it is a post-skin lift, so it never
	## needs a rebuild.
	out.append(TYPES.num("dock_y", "anatomy.placement.default.dock_y",
		"Default dock Y", "Dock distance trim when a mare has no override.", ANATOMY, "Placement") \
		.with_unit("mm").with_step(1.0).with_scale(1000.0).as_debug().as_hidden())

	## Dock scale for a mare with no override; it rebuilds the dock without touching the
	## tail.
	out.append(TYPES.num("dock_scale", "anatomy.placement.default.dock_scale",
		"Default dock scale", "Dock scale when a mare has no override.", ANATOMY, "Placement") \
		.with_unit("×").with_step(0.01).as_debug().as_hidden())

	## Side tilt of the tail seat for a mare with no override; the base stays put.
	out.append(TYPES.num("tail_tilt_deg", "anatomy.placement.default.tail_tilt_deg",
		"Default tail tilt", "Side tilt of the tail seat when a mare has no override.", ANATOMY, "Placement") \
		.with_unit("°").with_step(1.0).as_debug().as_hidden())

	## Model-space Y of the player part.
	out.append(TYPES.num("anon_offset_y", "anatomy.placement.anon.offset_y",
		"Anon Y", "Model-space placement of the player part.", ANATOMY, "Placement") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Model-space Z of the player part.
	out.append(TYPES.num("anon_offset_z", "anatomy.placement.anon.offset_z",
		"Anon Z", "Model-space placement of the player part.", ANATOMY, "Placement") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).as_debug())

	## Scale of the player part; Size scales the whole part relative to it.
	out.append(TYPES.num("anon_scale", "anatomy.placement.anon.scale",
		"Anon scale", "Scale of the player part.", ANATOMY, "Placement") \
		.with_unit("×").with_step(0.01).as_debug())

	## Overall size of the player part relative to its modelled size; the hip geometry follows
	## it every frame.
	out.append(TYPES.num("player_scale", "anatomy.player_scale", "Size",
		"Scale the player part relative to its default size.", ANATOMY, "You") \
		.with_unit("×").with_step(0.05).with_range(0.25, 3.0))

	## Shaft length; the head, hole grip and fluid point follow it, so a longer part also
	## renders a longer stroke.
	out.append(TYPES.num("part_length_scale", "anatomy.part_length_scale",
		"Length",
		"Stretch the shaft along its length. The head, hole grip and fluid point follow it.", ANATOMY, "You") \
		.with_unit("×").with_step(0.05).with_range(0.1, 3.0))

	## Thickness where the cock leaves his body; the grip reads it to size the hole.
	out.append(TYPES.num("part_base_scale", "anatomy.part_base_scale",
		"Base radius", "Thickness of the cock where it leaves his body.", ANATOMY, "You") \
		.with_unit("×").with_step(0.05).with_range(0.1, 3.0))

	## Thickness around the middle of the shaft.
	out.append(TYPES.num("part_mid_scale", "anatomy.part_mid_scale",
		"Mid radius", "Thickness of the cock around its middle.", ANATOMY, "You") \
		.with_unit("×").with_step(0.05).with_range(0.1, 3.0))

	## Thickness of the glans at the tip, which is what the grip measures.
	out.append(TYPES.num("part_head_scale", "anatomy.part_head_scale",
		"Head radius", "Thickness of the glans at the end of the shaft.", ANATOMY, "You") \
		.with_unit("×").with_step(0.05).with_range(0.1, 3.0))

	## Pulse of the shaft, with a lift while it is outside her; `anatomy/player.gd` drives it.
	out.append(TYPES.num("part_throb", "anatomy.part_throb", "Throb",
		"Heartbeat-like pulse of the shaft, with a slight upward beat while it is outside her. "
		+ "1 is subtle; 0 turns it off.", ANATOMY, "You") \
		.with_unit("×").with_step(0.05).with_range(0.0, 3.0))

	## Slides the cock base forward onto the front of the pelvis; a missionary act adds its own
	## inset on top.
	out.append(TYPES.num("part_front_m", "anatomy.part_front_m", "Cock forward",
		"Slide the cock's base forward from the hips so it sits on the front of the pelvis.", ANATOMY, "") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).with_range(-20.0, 20.0) \
		.as_debug())

	## How far the pelvis stays behind her rear surface before the depth gives way.
	out.append(TYPES.num("pelvis_gap_m", "anatomy.pelvis_gap_m", "Pelvis gap",
		"Keep the pelvis at least this far behind her rear surface; the depth gives way instead.", ANATOMY, "") \
		.with_unit("cm").with_step(0.5).with_scale(100.0).with_range(0.0, 10.0) \
		.as_debug())

	## Shows the vulva, anus and cock-tip markers during an act; it is a debug overlay.
	out.append(TYPES.flag("debug_aim_points", "features.debug_aim_points",
		"Show aim points", "Show the vulva, anus and cock-tip markers during an act.", ANATOMY, "") \
		.as_debug())

	## Collapses every loaded pony's tail; the small root cap pinned to her pelvis may remain.
	out.append(TYPES.flag("debug_hide_tails", "debug_hide_tails", "Hide tails",
		"Collapse every loaded pony's tail for debugging. The small tail root cap pinned to her pelvis may remain.", ANATOMY, "") \
		.as_debug())

	## Pads the gap between the cock and the vulva lips; positive opens them, negative grips
	## tighter. The missionary presets add to it.
	out.append(TYPES.num("vulva_hug_mm", "anatomy.vulva_hug_mm",
		"Vulva hug",
		"Pad the gap between the cock and the vulva lips. Positive opens the lips wider; negative grips tighter.", ANATOMY, "Holes") \
		.with_unit("mm").with_step(0.5).with_range(-5.0, 5.0) \
		.as_debug())

	## Pads the gap between the cock and the anal opening, on the same rule as the vulva pad.
	out.append(TYPES.num("anal_hug_mm", "anatomy.anal_hug_mm",
		"Anal hug",
		"Pad the gap between the cock and the anal opening. Positive opens it wider; negative grips tighter.", ANATOMY, "Holes") \
		.with_unit("mm").with_step(0.5).with_range(-5.0, 5.0) \
		.as_debug())

	## Raises or lowers the V2 anal penetration point; the mesh itself does not move.
	out.append(TYPES.num("anal_aim_mm", "anatomy.anal_aim_mm",
		"Anal aim height",
		"Raise or lower the V2 anal penetration point. Negative lowers it; the mesh itself does not move.", ANATOMY, "Holes") \
		.with_unit("mm").with_step(0.5).with_range(-40.0, 40.0) \
		.as_debug())

	## Pushes the visible ponut inward around the anal opening so the V2 hole and an oversized
	## shaft stop clipping the body.
	out.append(TYPES.num("anal_body_depth_mm", "anatomy.anal_body_depth_mm",
		"Anal body depth",
		"Push the visible body ponut inward around the anal opening so the V2 hole and an oversized shaft stop clipping the body.", ANATOMY, "Holes") \
		.with_unit("mm").with_step(1.0) \
		.as_debug())

	## How much of the opening happens top to bottom; a lower value keeps the top and bottom
	## lips tight on the shaft while the sides part.
	out.append(TYPES.num("lip_vertical", "anatomy.lip_vertical",
		"Lip vertical share",
		"How much of the opening happens top to bottom. Lower keeps the top and bottom lips tight on the shaft while the sides part.", ANATOMY, "Holes") \
		.with_unit("×").with_step(0.05).with_range(0.0, 1.0) \
		.as_debug())

	## Scales how far the body coat stretches around the vulva as the opening widens.
	out.append(TYPES.num("coat_spread", "anatomy.coat_spread",
		"Coat spread",
		"Multiplier for the body coat stretching around the vulva as the opening widens.", ANATOMY, "Holes") \
		.with_unit("×").with_step(0.05) \
		.as_debug())

	## Lateral radius of the coat cut behind the opening, as a share of the lip radius; keep it
	## at or below one so the cut stays under the lips, and zero turns the cut off.
	out.append(TYPES.num("coat_hole", "anatomy.coat_hole",
		"Coat hole width",
		"Lateral radius of the ellipse cut out of the body coat behind the vulva opening, as a share of the measured lip radius. Keep it at or below 1 so the cut stays under the lips; 0 turns the cut off.", ANATOMY, "Holes") \
		.with_unit("×").with_step(0.01) \
		.as_debug())

	## Vertical radius of the coat cut, as a share of the lip radius.
	out.append(TYPES.num("coat_hole_height", "anatomy.coat_hole_height",
		"Coat hole height",
		"Vertical radius of the coat cut, as a share of the measured lip radius. The lips reach further up and down than they do sideways, so this sits above the width; matching the width makes the cut round.", ANATOMY, "Holes") \
		.with_unit("×").with_step(0.01) \
		.as_debug())

	## How far behind the opening the cut reaches; keep it shorter than the inner cavity.
	## The coat reads it into its ring field with no code default.
	out.append(TYPES.num("coat_hole_depth_mm", "anatomy.coat_hole_depth_mm",
		"Coat hole depth",
		"How far behind the vulva opening the coat cut reaches. Keep it shorter than the anatomy's inner cavity.", ANATOMY, "Holes") \
		.with_unit("mm").with_step(1.0) \
		.as_debug())

	## Scales the no-jiggle zone around the vulva; zero turns the zone off and the coat wobbles
	## through the opening.
	out.append(TYPES.num("jiggle_still", "anatomy.jiggle_still",
		"Jiggle still zone",
		"Multiplier for the no-jiggle zone around the vulva. 0 turns the still zone off.", ANATOMY, "Holes") \
		.with_unit("×").with_step(0.05) \
		.as_debug())

	## Vertical half-axis of the still zone as a share of the lateral one;
	## anatomy/coat.gd turns it into the ellipsoid rings.
	out.append(TYPES.num("still_oval", "anatomy.still_oval",
		"Still zone oval",
		"Vertical half-axis of the still zone as a share of the lateral one. Lower makes it flatter.", ANATOMY, "Holes") \
		.with_unit("×").with_step(0.05) \
		.as_debug())

	## Share of the still zone that blends back to full jiggle at its rim; higher is softer.
	out.append(TYPES.num("still_fade", "anatomy.still_fade",
		"Still zone fade",
		"Share of the still zone used to blend back to full jiggle at the rim. Higher is softer.", ANATOMY, "Holes") \
		.with_unit("×").with_step(0.01) \
		.as_debug())

	## Vertical placement of the vulva still zone from its opening; the zone rides the coat's
	## local frame, so a pose change moves it.
	out.append(TYPES.num("still_height_mm", "anatomy.still_height_mm",
		"Still zone height",
		"Vertical placement of the vulva still zone from its opening; positive is higher, negative lower.",
		ANATOMY, "Holes") \
		.with_unit("mm").with_step(0.5) \
		.as_debug())

	## Overlays the still-zone ellipsoid on the body coat; `anatomy/coat.gd` draws it.
	out.append(TYPES.flag("draw_still_zones", "anatomy.draw_still_zones",
		"Draw still zones",
		"Overlay the vulva still-zone ellipsoid on the body coat.",
		ANATOMY, "Holes").as_debug())

	## Bends the anatomy shell around the hind-leg line instead of keeping the mesh rigid;
	## the bend is rebuilt when the coat line settles.
	out.append(TYPES.flag("coat_line", "anatomy.coat_line",
		"Coat line",
		"Bend the anatomy shell around the hind-leg line. Off keeps the mesh rigid.",
		ANATOMY, "").as_debug())

	## Draws the sampled rest line, the live bent line and a cross-section marker at each
	## sample; it is a debug overlay only.
	out.append(TYPES.flag("draw_coat_line", "anatomy.draw_coat_line",
		"Draw coat line",
		"Draw the sampled rest line, the live bent and stretched line, and a cross-section marker at each sample.",
		ANATOMY, "").as_debug())

	return out
