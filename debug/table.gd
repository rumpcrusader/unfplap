extends RefCounted
## The debug action table: the operation metadata, the wheel's pages and the pure queries over
## them. The service's action files run the action bodies; this module holds no state and no node.

## Debug actions; an id names the action file the registry runs. Only a settings button or a wheel
## slot fires an action; entries sharing a `row` must stay adjacent. The game's developer console is
## not part of this table: its own flag decides availability, and an act's control lock closes it for
## the duration.
const ACTIONS := {
	"reload_pose": {
		"label": "Reload posed base",
		"help": "Re-read the active pose's authored JSON without restarting the game. A running act picks it up.",
		"panel": false,
		"short": "Reload pose",
	},
	"facesit_variant": {
		"label": "Pose: face-sit",
		"help": "Toggle the internal bed face-sit in a live missionary act. Refuses while the pose changes, a kiss runs or the anatomy body is unavailable; never ends the act.",
		"panel": false,
		"short": "Face-sit",
		"requires": "facesit_pose",
	},
	"cowgirl_variant": {
		"label": "Pose: cowgirl",
		"help": "Toggle the internal cowgirl pose in a live missionary act. Refuses while the pose changes or the cowgirl asset is unavailable; never ends the act.",
		"panel": false,
		"short": "Cowgirl",
		"requires": "cowgirl_pose",
	},
	"show_data": {
		"label": "Show data",
		"help": "Print the aimed mare's target, cycle, gate, act, stool, history, prompt and bed data to the debug log.",
		"panel": false,
		"short": "Show data",
	},
	"bed_cuddle": {
		"label": "Bed cuddle",
		"help": "Sit or lie Anon on the bed and invite the aimed mare to the stock cuddle.",
		"panel": false,
		"short": "Bed cuddle",
	},
	"sex_ready": {
		"label": "Make sex-ready",
		"help": "Clear the aimed mare's busy state, give her a dating record and a neutral mood so the act gate opens. Her romance tier is untouched.",
		"panel": false,
		"short": "Sex ready",
	},
	"deep_stretch": {
		"label": "Force deep stretch",
		"help": "Play Idle Life's deep stretch on the aimed mare, or on the live act's pony. It interrupts her current idle and plays to the end.",
		"panel": false,
		"short": "Deep stretch",
	},
	"give_stool": {
		"label": "Give footstool",
		"help": "Add a footstool to Anon's briefcase.",
		"panel": false,
		"short": "Footstool",
	},
	"cycle_heat": {
		"label": "Force heat",
		"help": "Put the aimed mare in heat for this session, or clear heat when she is already in it.",
		"panel": false,
		"short": "Force heat",
		"phase": "heat",
		"match_label": "Clear heat",
		"match_short": "Clear heat",
	},
	"force_tolerance_warning": {
		"label": "Force neglect warning",
		"help": "Trigger the active act's next neglect warning.",
		"panel": false,
		"short": "Neglect warning",
	},
	"force_tolerance_stop": {
		"label": "Force neglect stop",
		"help": "Make the active mare stop the act through the neglect path.",
		"panel": false,
		"short": "Neglect stop",
	},
	"force_climax": {
		"label": "Force climax",
		"help": "Fill the live act's meter and trigger her climax now. The act's normal climax phase runs and its climax limit still ends in the afterglow.",
		"panel": false,
		"short": "Climax",
	},
	"force_act_face": {
		"label": "Force act face",
		"help": "Cycle the game's expression faces on the active act or the aimed mare.",
		"panel": false,
		"short": "Next face",
	},
	"force_glance": {
		"label": "Glance back",
		"help": "Turn the standing act's over-the-shoulder glance left, right or off.",
		"panel": false,
		"short": "Glance",
		"requires": "glance_pose",
	},
	# integration: the generic form change. The slots are act-wheel only while an installed
	# provider is live; the act's handover owns the swap.
	"form_true": {
		"label": "Form: true form",
		"help": "Ask the active shape-changing mare to show her own form. The body swaps and the act continues.",
		"panel": false,
		"short": "True form",
		"requires": "shape_source",
	},
	"form_name": {
		"label": "Form: next named shape",
		"help": "Change her to the next shipped adult mare's shape. The body swaps and the act continues.",
		"panel": false,
		"short": "Named shape",
		"requires": "shape_source",
	},
	# integration: one placement editor for anatomy, tail and dock. The target pill above the
	# actions selects the global default or the pointed mare.
	"anatomy_up": {"label": "Anatomy placement up", "help": "Move the selected placement up 5 mm.",
		"tab": "anatomy", "row": "Anatomy placement", "short": "Up"},
	"anatomy_down": {"label": "Anatomy placement down", "help": "Move the selected placement down 5 mm.",
		"tab": "anatomy", "row": "Anatomy placement", "short": "Down"},
	"anatomy_forward": {"label": "Anatomy placement forward", "help": "Move the selected placement forward 5 mm.",
		"tab": "anatomy", "row": "Anatomy placement", "short": "Forward"},
	"anatomy_back": {"label": "Anatomy placement back", "help": "Move the selected placement back 5 mm.",
		"tab": "anatomy", "row": "Anatomy placement", "short": "Back"},
	"anatomy_pitch_up": {"label": "Anatomy pitch up", "help": "Pitch the selected placement up 1 degree.",
		"tab": "anatomy", "row": "Anatomy pitch", "short": "Pitch +"},
	"anatomy_pitch_down": {"label": "Anatomy pitch down", "help": "Pitch the selected placement down 1 degree.",
		"tab": "anatomy", "row": "Anatomy pitch", "short": "Pitch −"},
	"anatomy_scale_up": {"label": "Anatomy bigger", "help": "Scale the selected placement up by 0.02.",
		"tab": "anatomy", "row": "Anatomy pitch", "short": "Bigger"},
	"anatomy_scale_down": {"label": "Anatomy smaller", "help": "Scale the selected placement down by 0.02.",
		"tab": "anatomy", "row": "Anatomy pitch", "short": "Smaller"},
	"tail_seat_up": {"label": "Tail placement up", "help": "Move the selected tail seat 5 mm up.",
		"tab": "anatomy", "row": "Tail placement", "short": "Up"},
	"tail_seat_down": {"label": "Tail placement down", "help": "Move the selected tail seat 5 mm down.",
		"tab": "anatomy", "row": "Tail placement", "short": "Down"},
	"tail_seat_forward": {"label": "Tail placement forward", "help": "Move the selected tail seat 5 mm toward her head.",
		"tab": "anatomy", "row": "Tail placement", "short": "Fwd"},
	"tail_seat_back": {"label": "Tail placement back", "help": "Move the selected tail seat 5 mm toward her rump.",
		"tab": "anatomy", "row": "Tail placement", "short": "Back"},
	"tail_tilt_left": {"label": "Tail tilt left", "help": "Tilt the selected tail 1 degree left.",
		"tab": "anatomy", "row": "Tail tilt", "short": "Left"},
	"tail_tilt_right": {"label": "Tail tilt right", "help": "Tilt the selected tail 1 degree right.",
		"tab": "anatomy", "row": "Tail tilt", "short": "Right"},
	"tail_dock_up": {"label": "Dock placement up", "help": "Move the selected dock 5 mm toward her tail.",
		"tab": "anatomy", "row": "Dock placement", "short": "Up"},
	"tail_dock_down": {"label": "Dock placement down", "help": "Move the selected dock 5 mm away from her tail.",
		"tab": "anatomy", "row": "Dock placement", "short": "Down"},
	"tail_dock_scale_up": {"label": "Dock placement bigger", "help": "Grow the selected dock 5%.",
		"tab": "anatomy", "row": "Dock placement", "short": "Larger"},
	"tail_dock_scale_down": {"label": "Dock placement smaller", "help": "Shrink the selected dock 5%.",
		"tab": "anatomy", "row": "Dock placement", "short": "Smaller"},
	"placement_print": {"label": "Print placement to log",
		"help": "Print the selected placement and every live tail seat to the debug log.",
		"tab": "anatomy", "row": "Placement file", "bare": true, "short": "Print to log"},
	"placement_reset": {"label": "Reset placement", "help": "Reset the selected placement to its shipped default.",
		"tab": "anatomy", "row": "Placement file", "bare": true, "short": "Reset"},
}

## The wheel's two context pages, clockwise from the top; the live act chooses one.
const WHEEL_PAGES := {
	"mare": {
		"title": "Mare",
		"actions": ["show_data", "bed_cuddle", "cycle_heat", "sex_ready",
			"deep_stretch", "give_stool"],
	},
	"act": {
		"title": "Act",
		"actions": ["show_data", "force_climax", "facesit_variant", "cowgirl_variant",
			"form_true", "form_name", "force_tolerance_warning", "force_tolerance_stop",
			"force_act_face", "force_glance", "deep_stretch", "reload_pose"],
	},
}

## The wheel's root page for the current act state.
static func wheel_root(act_live: bool) -> String:
	return "act" if act_live else "mare"

## The action ids on one wheel page, in clockwise order. An action whose `requires` gate is
## closed is left off the wheel, the same rule the settings block uses.
static func wheel_actions(page: String, node: Node = null) -> Array[String]:
	var out: Array[String] = []
	var entry: Variant = WHEEL_PAGES.get(page)
	if not entry is Dictionary:
		return out
	var actions: Variant = (entry as Dictionary).get("actions", [])
	if actions is Array:
		for name: Variant in actions:
			if action_available(str(name), node):
				out.append(str(name))
	return out

## The action's optional runtime gate. `shape_source` keeps the form buttons off every surface
## while no shape-changing source is installed; `facesit_pose` keeps the face-sit toggle on its two
## live poses; `cowgirl_pose` adds the asset and rig readiness its authored pose needs; `glance_pose`
## keeps the glance toggle on a standing live act. A node that answers the gate's read may be
## passed; the executor is the one that does.
static func action_available(name: String, node: Node = null) -> bool:
	var entry: Variant = ACTIONS.get(name)
	if not entry is Dictionary:
		return false
	var required := str((entry as Dictionary).get("requires", ""))
	if required.is_empty():
		return true
	var gate_method := ""
	if required == "shape_source":
		gate_method = "shape_source_active"
	elif required == "facesit_pose":
		gate_method = "facesit_available"
	elif required == "cowgirl_pose":
		gate_method = "cowgirl_available"
	elif required == "glance_pose":
		gate_method = "glance_available"
	else:
		return false
	var gate: Variant = node
	if not is_instance_valid(gate) or not gate.has_method(gate_method):
		return false
	return bool(gate.call(gate_method))

static func wheel_title(page: String) -> String:
	var entry: Variant = WHEEL_PAGES.get(page)
	return str((entry as Dictionary).get("title", page)) if entry is Dictionary else page

## The action's full label, or the match label when the target is already in its `phase`.
static func action_label(name: String, node: Node = null) -> String:
	return _action_text(name, node, "label", "match_label")

## The action's compact label, or the match label when the target is already in its `phase`.
static func action_short(name: String, node: Node = null) -> String:
	return _action_text(name, node, "short", "match_short")

static func _action_text(name: String, node: Node, key: String, match_key: String) -> String:
	var entry: Variant = ACTIONS.get(name)
	if not entry is Dictionary:
		return name
	var action: Dictionary = entry
	var text := str(action.get(key, action.get("label", name)))
	var phase := str(action.get("phase", ""))
	if phase.is_empty():
		return text
	if not is_instance_valid(node):
		return text
	# The label seam takes the executor or any node that answers the phase read.
	var phase_node: Variant = node
	if not phase_node.has_method("debug_cycle_phase"):
		return text
	if str(phase_node.call("debug_cycle_phase")) != phase:
		return text
	return str(action.get(match_key, text))

## Run one action on `node`. Returns its message, or "" when no node can run it.
static func run(name: String, node: Node) -> String:
	if not ACTIONS.has(name):
		return ""
	if not is_instance_valid(node) or not node.has_method("debug_action"):
		return ""
	return str(node.call("debug_action", name))

## The wheel's open gate for one frame's facts: debug on, desktop, in a world, unpaused, desktop
## eye, focused window, captured cursor, no menu, no text field and the left button released.
static func wheel_gate(debug_on: bool, headless: bool, in_world: bool, paused: bool,
		headset: bool, focused: bool, captured: bool, menu_open: bool, typing: bool,
		left_held: bool) -> bool:
	if not debug_on or headless or not in_world or paused or headset or not focused:
		return false
	return captured and not menu_open and not typing and not left_held
