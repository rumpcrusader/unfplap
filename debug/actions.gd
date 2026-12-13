extends RefCounted
## The debug action registry: one instance per action file, so an action that cycles a face or a
## shape keeps its index across presses. The table's ids are the keys; the executor dispatches here.

const ACTION := preload("res://mods/unfplap/debug/action.gd")
const RELOAD_POSE := preload("res://mods/unfplap/debug/actions/reload_pose.gd")
const FACESIT_VARIANT := preload("res://mods/unfplap/debug/actions/facesit_variant.gd")
const COWGIRL_VARIANT := preload("res://mods/unfplap/debug/actions/cowgirl_variant.gd")
const SHOW_DATA := preload("res://mods/unfplap/debug/actions/show_data.gd")
const BED_CUDDLE := preload("res://mods/unfplap/debug/actions/bed_cuddle.gd")
const SEX_READY := preload("res://mods/unfplap/debug/actions/sex_ready.gd")
const DEEP_STRETCH := preload("res://mods/unfplap/debug/actions/deep_stretch.gd")
const GIVE_STOOL := preload("res://mods/unfplap/debug/actions/give_stool.gd")
const CYCLE_HEAT := preload("res://mods/unfplap/debug/actions/cycle_heat.gd")
const FORCE_TOLERANCE_WARNING := preload("res://mods/unfplap/debug/actions/force_tolerance_warning.gd")
const FORCE_TOLERANCE_STOP := preload("res://mods/unfplap/debug/actions/force_tolerance_stop.gd")
const FORCE_CLIMAX := preload("res://mods/unfplap/debug/actions/force_climax.gd")
const FORCE_ACT_FACE := preload("res://mods/unfplap/debug/actions/force_act_face.gd")
const FORCE_GLANCE := preload("res://mods/unfplap/debug/actions/force_glance.gd")
const FORM_TRUE := preload("res://mods/unfplap/debug/actions/form_true.gd")
const FORM_NAME := preload("res://mods/unfplap/debug/actions/form_name.gd")
const ANATOMY_UP := preload("res://mods/unfplap/debug/actions/anatomy_up.gd")
const ANATOMY_DOWN := preload("res://mods/unfplap/debug/actions/anatomy_down.gd")
const ANATOMY_FORWARD := preload("res://mods/unfplap/debug/actions/anatomy_forward.gd")
const ANATOMY_BACK := preload("res://mods/unfplap/debug/actions/anatomy_back.gd")
const ANATOMY_PITCH_UP := preload("res://mods/unfplap/debug/actions/anatomy_pitch_up.gd")
const ANATOMY_PITCH_DOWN := preload("res://mods/unfplap/debug/actions/anatomy_pitch_down.gd")
const ANATOMY_SCALE_UP := preload("res://mods/unfplap/debug/actions/anatomy_scale_up.gd")
const ANATOMY_SCALE_DOWN := preload("res://mods/unfplap/debug/actions/anatomy_scale_down.gd")
const TAIL_SEAT_UP := preload("res://mods/unfplap/debug/actions/tail_seat_up.gd")
const TAIL_SEAT_DOWN := preload("res://mods/unfplap/debug/actions/tail_seat_down.gd")
const TAIL_SEAT_FORWARD := preload("res://mods/unfplap/debug/actions/tail_seat_forward.gd")
const TAIL_SEAT_BACK := preload("res://mods/unfplap/debug/actions/tail_seat_back.gd")
const TAIL_TILT_LEFT := preload("res://mods/unfplap/debug/actions/tail_tilt_left.gd")
const TAIL_TILT_RIGHT := preload("res://mods/unfplap/debug/actions/tail_tilt_right.gd")
const TAIL_DOCK_UP := preload("res://mods/unfplap/debug/actions/tail_dock_up.gd")
const TAIL_DOCK_DOWN := preload("res://mods/unfplap/debug/actions/tail_dock_down.gd")
const TAIL_DOCK_SCALE_UP := preload("res://mods/unfplap/debug/actions/tail_dock_scale_up.gd")
const TAIL_DOCK_SCALE_DOWN := preload("res://mods/unfplap/debug/actions/tail_dock_scale_down.gd")
const PLACEMENT_RESET := preload("res://mods/unfplap/debug/actions/placement_reset.gd")
const PLACEMENT_PRINT := preload("res://mods/unfplap/debug/actions/placement_print.gd")

## The action id to its one file; the table's ids must match this set.
const ACTIONS := {
	"reload_pose": RELOAD_POSE,
	"facesit_variant": FACESIT_VARIANT,
	"cowgirl_variant": COWGIRL_VARIANT,
	"show_data": SHOW_DATA,
	"bed_cuddle": BED_CUDDLE,
	"sex_ready": SEX_READY,
	"deep_stretch": DEEP_STRETCH,
	"give_stool": GIVE_STOOL,
	"cycle_heat": CYCLE_HEAT,
	"force_tolerance_warning": FORCE_TOLERANCE_WARNING,
	"force_tolerance_stop": FORCE_TOLERANCE_STOP,
	"force_climax": FORCE_CLIMAX,
	"force_act_face": FORCE_ACT_FACE,
	"force_glance": FORCE_GLANCE,
	"form_true": FORM_TRUE,
	"form_name": FORM_NAME,
	"anatomy_up": ANATOMY_UP,
	"anatomy_down": ANATOMY_DOWN,
	"anatomy_forward": ANATOMY_FORWARD,
	"anatomy_back": ANATOMY_BACK,
	"anatomy_pitch_up": ANATOMY_PITCH_UP,
	"anatomy_pitch_down": ANATOMY_PITCH_DOWN,
	"anatomy_scale_up": ANATOMY_SCALE_UP,
	"anatomy_scale_down": ANATOMY_SCALE_DOWN,
	"tail_seat_up": TAIL_SEAT_UP,
	"tail_seat_down": TAIL_SEAT_DOWN,
	"tail_seat_forward": TAIL_SEAT_FORWARD,
	"tail_seat_back": TAIL_SEAT_BACK,
	"tail_tilt_left": TAIL_TILT_LEFT,
	"tail_tilt_right": TAIL_TILT_RIGHT,
	"tail_dock_up": TAIL_DOCK_UP,
	"tail_dock_down": TAIL_DOCK_DOWN,
	"tail_dock_scale_up": TAIL_DOCK_SCALE_UP,
	"tail_dock_scale_down": TAIL_DOCK_SCALE_DOWN,
	"placement_print": PLACEMENT_PRINT,
	"placement_reset": PLACEMENT_RESET,
}

var _instances: Dictionary = {}


func _init() -> void:
	for id: String in ACTIONS:
		var script: Variant = ACTIONS[id]
		_instances[id] = script.new()


## Every registered action id, for the table-id contract check.
func ids() -> Array:
	return ACTIONS.keys()


func run(id: String, host) -> String:
	var action: ACTION = _instances.get(id) as ACTION
	return action.run(host) if action != null else ""
