extends "res://mods/unfplap/debug/action.gd"
## Change the active shape-changing mare to the next shipped adult shape; the action's index
## cycles the list without a settings write.
const HOST := preload("res://mods/unfplap/debug/host.gd")
const DEBUG_FORM := preload("res://mods/unfplap/debug/form.gd")
## The debug name action cycles these shipped adult mares, so the lab can test more than one fit
## without a text prompt. Player-named shapes belong to the dialogue path.
const FORM_DEBUG_SHAPES := ["fluttershy", "rarity", "applejack", "pinkie_pie", "twilight_sparkle"]

var _shape_index := 0


func run(host: HOST) -> String:
	var shape := str(FORM_DEBUG_SHAPES[_shape_index % FORM_DEBUG_SHAPES.size()])
	_shape_index += 1
	return DEBUG_FORM.change(host, false, shape)
