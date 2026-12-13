extends "res://mods/unfplap/debug/action.gd"
## The wheel's true-form request: the live act's own handover owns the swap, so the act keeps
## running while her body changes.
const HOST := preload("res://mods/unfplap/debug/host.gd")
const DEBUG_FORM := preload("res://mods/unfplap/debug/form.gd")


func run(host: HOST) -> String:
	return DEBUG_FORM.change(host, true, "")
