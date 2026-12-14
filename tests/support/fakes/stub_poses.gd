extends "res://mods/unfplap/poses/api.gd"
## A suite's pose service: one neutral pose handle, no engine and no body-bound nodes. The act
## suites that test only the Act's own lifecycle use it instead of building the real pose graph.

const FAKE := preload("res://mods/unfplap/tests/support/fakes/fake_pose.gd")


func begin(_mare: Node3D, host: Object, _parent: Node) -> PT.Pose:
	var pose := FAKE.FakePose.new()
	var request: Variant = host.get("request") if host != null else null
	var id := str(request.pose) if request != null else "standing"
	pose.pose = id
	pose.handle.id = id
	pose.family_name = "standing" if id.begins_with("standing") else "bed"
	pose.handle.family = pose.family_name
	return pose


func release(_handle: PT.Pose) -> void:
	pass


func on_world_closed() -> void:
	pass


func shutdown() -> void:
	pass
