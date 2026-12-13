extends "res://mods/unfplap/debug/action.gd"
## Queue the live act's next neglect warning; the consent part consumes it on its next tick.
const HOST := preload("res://mods/unfplap/debug/host.gd")
const DEBUG_ACT := preload("res://mods/unfplap/debug/act.gd")


func run(host: HOST) -> String:
	return DEBUG_ACT.force_tolerance(host, "warning")
