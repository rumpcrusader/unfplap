extends RefCounted
## One debug action's body. The registry keeps one instance per action, so an action that cycles a
## face or a shape can carry its index without a static or a settings write.

const HOST_TYPE := preload("res://mods/unfplap/debug/host.gd")


func run(_host: HOST_TYPE) -> String:
	return ""
