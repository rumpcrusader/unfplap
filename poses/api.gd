extends "res://mods/unfplap/shared/service.gd"
## The pose service: one process-lifetime registry and one live pose session per act.
##
## The Act and the initiators only see this facade and the typed handle it returns. Definitions,
## transitions, assets and the runtime stay private to `poses/`.

const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/poses/host.gd")
const SESSION := preload("res://mods/unfplap/poses/session.gd")
const AUTHORED := preload("res://mods/unfplap/poses/authored_pose.gd")
const SPECS := preload("res://mods/unfplap/poses/definitions.gd")

var _sessions: Dictionary[int, PT.Pose] = {}


## World open: parse every offered pose asset and the spec table once at world load rather than
## on the first act's pose build. The shared caches survive later world opens.
func on_world(_host: Node) -> void:
	SPECS.table()
	for id: String in SPECS.ids():
		var row := SPECS.spec(id)
		if str(row.get("frame", "")) != "bed":
			continue
		var path := str(row.get("asset", ""))
		if not path.is_empty():
			AUTHORED.shared(path)


## One live pose session bound to the Act's host record. The Act keeps the returned handle and
## drives it; the service keeps the same object only to release it on a world close.
func begin(mare: Node3D, host: BINDINGS, parent: Node) -> PT.Pose:
	var session := SESSION.new(mare, host, parent)
	_sessions[session.get_instance_id()] = session
	return session


## The one explicit disposal the service owns. The Act calls the handle's own teardown first; this
## drops the service's last reference so a leaked act cannot keep the graph alive.
func release(handle: PT.Pose) -> void:
	if handle == null:
		return
	_dispose(handle)
	_sessions.erase(handle.get_instance_id())


func on_world_closed() -> void:
	for handle: PT.Pose in _sessions.values():
		if is_instance_valid(handle):
			_dispose(handle)
	_sessions.clear()


func shutdown() -> void:
	on_world_closed()


## The service's last-resort disposal. The Act normally exits and releases its own handle; this
## breaks the same graph if the act is gone before it could, including a session begun and never
## started (whose exit is the only graph break).
func _dispose(handle: PT.Pose) -> void:
	handle.exit()
	if not handle.idle():
		handle.leave_pose_start()
		handle.leave_pose_body()
		handle.release_pose()
		handle.restore_bones()
