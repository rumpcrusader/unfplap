extends "res://mods/unfplap/debug/action.gd"
## Force or clear the aimed mare's diestrus override for this session; the cycle helper owns the
## toggle and the message.
const HOST := preload("res://mods/unfplap/debug/host.gd")
const DEBUG_CYCLE := preload("res://mods/unfplap/debug/cycle.gd")
const CYCLE := preload("res://mods/unfplap/shared/cycle.gd")


func run(host: HOST) -> String:
	return DEBUG_CYCLE.toggle(host, CYCLE.DIESTRUS)
