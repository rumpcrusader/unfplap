extends "res://mods/unfplap/tests/support/suite.gd"
## The pose service facade: one live session per begin, the explicit release, and the world-close
## cleanup. It uses the real session and a partial host, so the service's ownership is exercised
## without building the scene.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/poses/runtime/test_service.gd

const POSES := preload("res://mods/unfplap/poses/api.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const TYPES := preload("res://mods/unfplap/shared/types.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")


func run() -> void:
	var service := POSES.new()
	root.add_child(service)
	var mare := Node3D.new()
	root.add_child(mare)
	var host := BINDINGS.new()
	host.request = TYPES.ActStartRequest.new()
	host.request.pose = CATALOG.STANDING
	host.request.mare = mare
	host.mare_id = "service_mare"
	var handle: PT.Pose = service.begin(mare, host, root)
	check(handle != null, "the service begins one session")
	check(handle.view() != null, "the session publishes its view")
	check(handle.pose_id().is_empty(), "a begun session has not requested a pose yet")
	service.release(handle)
	check(service.get("_sessions").is_empty(), "the explicit release drops the service reference")
	var second: PT.Pose = service.begin(mare, host, root)
	check(second != null, "a second session can begin")
	service.on_world_closed()
	check(service.get("_sessions").is_empty(), "the world close drops every session")
	root.remove_child(service)
	service.free()
	root.remove_child(mare)
	mare.free()
	if failures == 0:
		print("POSE_SERVICE_PASS")
	finish()
