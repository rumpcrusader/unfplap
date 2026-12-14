extends RefCounted
## The act's own Anon body and its `anon` channel: the adapter on the runtime host, its authored
## asset pair and the placement the render frame applies.

const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const MISSIONARY_ANON := preload("res://mods/unfplap/poses/missionary_anon.gd")
const AUTHORED := preload("res://mods/unfplap/poses/authored_pose.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

const NO_CHANNEL := {}

var _session: Variant = null
## The node the adapter is installed under: the Act, so the body's lifetime is the act's.
var _host: Node = null
var _body: MISSIONARY_ANON = null


func _init(session: Variant, host: Node = null) -> void:
	_session = session
	_host = host if is_instance_valid(host) else null


## The release's break: the host stops pointing at the engine and the Act, and lets go of the
## adapter it installed, which the teardown has already restored and freed.
func _release_graph() -> void:
	_session = null
	_host = null
	_body = null


## Apply the `act_body` specs' Anon channel (`hold`, `blend`, `switch`) and bind the authored asset
## pair for it; the player-body specs never install the adapter.
func apply_channel(view: POSE_VIEW) -> void:
	var anon := view.anon
	if str(anon.get("mode", "")) != "act_body":
		return
	_install()
	if not is_instance_valid(_body):
		return
	if _session._run == null:
		# Outside an edge the spec's profile is the hold and both assets are the live one.
		var live: AUTHORED = _session._assets.live_asset()
		_body.set_pose_assets(live, live, 1.0)
		_body.pose_changed(str(anon.get("profile", "")), 1.0)
		return
	var channel := _anon_channel()
	match str(channel.get("kind", "hold")):
		"blend":
			var blend := clampf(view.weight, 0.0, 1.0)
			_body.set_pose_assets(_session._from_asset, _session._target_asset, blend)
			_body.set_weight(blend)
			# The cowgirl share eases with the side that owns it: on the way in Anon gives it up as
			# her ride comes in, and on the way out he takes it back. Without this the share changes
			# in one frame when the edge completes and his pelvis snaps.
			var share_profile := str(anon.get("profile", ""))
			var share_weight := blend
			if str(view.from_id) == CATALOG.COWGIRL and str(view.to_id) != CATALOG.COWGIRL:
				share_profile = CATALOG.COWGIRL
				share_weight = 1.0 - blend
			elif str(view.to_id) == CATALOG.COWGIRL \
					and str(view.from_id) != CATALOG.COWGIRL:
				share_profile = CATALOG.COWGIRL
				share_weight = blend
			_body.pose_changed(share_profile, share_weight)
		"switch":
			var switched := str(channel.get("profile", ""))
			if switched.is_empty():
				switched = str(channel.get("set", ""))
			if switched.is_empty():
				switched = str(anon.get("profile", ""))
			_body.set_pose_assets(_session._target_asset, _session._target_asset, 1.0)
			_body.pose_changed(switched, 1.0)
		_:
			# A hold keeps the adapter's current profile, weight and asset pair.
			pass


## Clear the bridge handle first, then restore and free the act body once. A transition never
## reaches this.
func release() -> void:
	if not is_instance_valid(_body):
		_body = null
		return
	_body.remove()
	_session._drop(_body)
	_body = null


## Place the installed adapter for one render frame, when the live space is real.
func apply_render(frame: Transform3D, body_scale: float) -> void:
	if is_instance_valid(_body) and frame.origin.is_finite():
		_body.apply(frame, body_scale)


## Point an installed adapter at one live asset pair, at full weight.
func sync_assets(asset: AUTHORED) -> void:
	if is_instance_valid(_body):
		_body.set_pose_assets(asset, asset, 1.0)


## True while the act body is installed and its adapter is active.
func live() -> bool:
	return is_instance_valid(_body) and bool(_body.get("active"))


## The act body's authored mouth point; INF when it is missing, inactive or non-finite.
func mouth_point() -> Vector3:
	if not live():
		return Vector3.INF
	var value: Variant = _body.mouth_point()
	return value if value is Vector3 and (value as Vector3).is_finite() else Vector3.INF


## The act body's placed eye transform, or null while no body is installed or none is cached.
func eye_transform() -> Variant:
	return _body.eye_transform() if is_instance_valid(_body) else null


## The act body's placed avatar transform, or the identity when no body is installed.
func transform() -> Transform3D:
	if not is_instance_valid(_body):
		return Transform3D.IDENTITY
	var avatar: Variant = _body.get("avatar")
	return (avatar as Node3D).global_transform if avatar is Node3D else Transform3D.IDENTITY


func refresh_palm() -> void:
	if is_instance_valid(_body):
		_body.refresh_palm()


## The act body's node, or null when none is installed.
func node() -> Node:
	return _body if is_instance_valid(_body) else null


## The live edge's `anon` channel, or the empty hold. Outside an edge the spec's profile holds.
func _anon_channel() -> Dictionary:
	if _session._run == null:
		return NO_CHANNEL
	var channels_value: Variant = _session._run.edge.get("channels", {})
	if not channels_value is Dictionary:
		return NO_CHANNEL
	var value: Variant = (channels_value as Dictionary).get("anon")
	return value as Dictionary if value is Dictionary else NO_CHANNEL


## True on a bed spec's `act_body` mode for desktop human Anon.
func _wanted() -> bool:
	var bindings: BINDINGS = _session._bindings()
	if bindings == null or str(_session._view.anon.get("mode", "")) != "act_body":
		return false
	if bindings.player != null and bindings.player.is_pony():
		return false
	return not WORLD.headset_view()


## The act's own Anon body, created under the Act node. The pose service owns it and frees it.
func _install() -> void:
	if is_instance_valid(_body):
		return
	var host := _host
	if not is_instance_valid(host) or not _wanted():
		return
	var body := MISSIONARY_ANON.new()
	body.name = "UnfplapMissionaryAnon"
	host.add_child(body)
	if not body.install(_session._bindings()):
		host.remove_child(body)
		body.queue_free()
		return
	body.set_pose_assets(_session._assets.live_asset(), _session._assets.live_asset(), 1.0)
	_body = body
