extends RefCounted
## Smack hand choice and pose target: the flank/cheek query, jitter and the coat frame.

const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const PORT := preload("res://mods/unfplap/act/hands/port.gd")
const PLACEMENT := preload("res://mods/unfplap/act/hands/placement.gd")
const Coat := preload("res://mods/unfplap/body/coat.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const SMACK_UP_M := 0.08
const SMACK_BACK_M := 0.08

## The coordinator, held weakly: it owns this module, so a strong link back would be a cycle.
var _host_ref: WeakRef = null
var _coat := MODEL.CoatContext.new()


func _init(port: PORT = null) -> void:
	_host_ref = weakref(port)


## The coordinator, or null once it has released this module.
func _host() -> PORT:
	return _host_ref.get_ref() as PORT


## The coat view of the presented body, or null outside an act.
func _coat_view() -> Coat:
	var host := _host()
	var body := host.body() if host != null else null
	return body.coat() if body != null else null


## The smack hand: the free hand while one is busy, a random one while both are.
static func choose_hand(busy_left: bool, busy_right: bool, pick: float) -> MODEL.Side:
	if busy_left and busy_right:
		return MODEL.Side.LEFT if pick < 0.5 else MODEL.Side.RIGHT
	if busy_left:
		return MODEL.Side.RIGHT
	if busy_right:
		return MODEL.Side.LEFT
	return MODEL.Side.NONE


## The lean picks a cheek; a positive lean takes the left hand.
static func side_from_lean(lean_side: float) -> MODEL.Side:
	if lean_side > 0.0:
		return MODEL.Side.LEFT
	if lean_side < 0.0:
		return MODEL.Side.RIGHT
	return MODEL.Side.NONE


static func finger_hint(caressing: bool, forward: Vector3) -> Vector3:
	if caressing:
		var hint := forward.normalized()
		if hint.length_squared() > 0.5:
			return hint
		return Vector3.FORWARD
	return Vector3.DOWN


## Free-hand query offset from the cheek mark centre; both terms scale with the pony.
static func query_offset(height_m: float, hind_m: float, scale: float,
		up: Vector3, back: Vector3) -> Vector3:
	return up.normalized() * (height_m * scale) + back.normalized() * (hind_m * scale)


## Resolve the swing for the current act: the hand, the pose target and its frames.
func target(caress_left: bool, caress_right: bool, reach_left: bool, reach_right: bool,
		lean_side: float, standing: bool,
		presentation: MODEL.SmackPresentation) -> MODEL.SmackTarget:
	var out := MODEL.SmackTarget.new()
	out.standing = standing
	var values := presentation if presentation != null else MODEL.SmackPresentation.new()
	var host := _host()
	if host == null:
		return out
	var busy_left := caress_left or reach_left
	var busy_right := caress_right or reach_right
	var side := choose_hand(busy_left, busy_right, randf())
	if side == MODEL.Side.NONE:
		side = side_from_lean(lean_side)
		if side == MODEL.Side.NONE:
			side = MODEL.Side.LEFT if randf() < 0.5 else MODEL.Side.RIGHT
	out.side = side
	out.index = MODEL.side_index(side)
	out.caressing = caress_left if side == MODEL.Side.LEFT else caress_right
	out.reaching = reach_left if side == MODEL.Side.LEFT else reach_right
	out.from_coat = out.caressing or out.reaching
	var coat := _coat_view()
	if coat == null or not coat.impact_ready():
		return out
	if host.driver() == null:
		return out
	var hand_side := side
	out.from_frame = host.hand_frame(hand_side)
	if not out.from_frame.is_finite():
		return out
	var at := Vector3.INF
	var normal := Vector3.UP
	var side_key := MODEL.side_key(hand_side)
	var centre_local := coat.cheek_local_centre(side_key)
	var normal_local := coat.cheek_local_normal(side_key)
	var pony := host.pony()
	if centre_local.is_finite() and normal_local.length_squared() > 0.5 \
			and is_instance_valid(pony):
		var basis := coat.transform().basis
		# Map the pony's backward and world-up directions into the flank frame.
		var back_local: Vector3 = (basis.inverse() * pony.global_basis.z).normalized()
		var up_local: Vector3 = (basis.inverse() * Vector3.UP).normalized()
		var angle := randf() * TAU
		var radius := sqrt(randf()) * host.smack_zone_radius()
		at = centre_local + back_local * (SMACK_BACK_M + cos(angle) * radius) \
			+ up_local * (SMACK_UP_M + sin(angle) * radius)
		var frame := coat.frame()
		normal = (frame.basis.inverse().transposed() * normal_local).normalized()
		var outward: Vector3 = (frame * centre_local) - pony.global_position
		outward.y = 0.0
		if outward.length_squared() > 0.001 and normal.dot(outward.normalized()) < 0.0:
			normal = -normal
	# Standing targets the bottom of the chosen cheek, not the decal centre. The cheek-centre
	# target above remains the fallback when the patch is unavailable.
	if standing:
		var standing_target := _standing_target(hand_side, out.from_frame.origin, out.caressing,
			coat, values)
		if standing_target != null:
			at = standing_target.local
			normal = standing_target.normal
	out.at = at
	out.normal = normal
	if not at.is_finite():
		return out
	var engine := host.engine()
	if not is_instance_valid(pony) or engine == null:
		return out
	var world_centre: Vector3 = coat.frame() * at
	var forward := -pony.global_basis.z.normalized()
	var context := _coat_context()
	var clearance := PLACEMENT.palm_clearance_for(host.body_scale(), C.hover_m)
	out.target = engine.coat_frame(host.body(), hand_side, world_centre, normal,
		finger_hint(out.caressing, forward), clearance, context)
	out.valid = out.target.is_finite()
	return out


func _coat_context() -> MODEL.CoatContext:
	_coat.contact_smooth = 0.0
	_coat.normal_deg_s = 0.0
	_coat.ignore.assign(C.ignore)
	_coat.delta = 0.016
	return _coat


## The standing smack target: the bottom of the chosen cheek, or the busy hand's own point.
func _standing_target(side: MODEL.Side, hand_world: Vector3, caressing: bool,
		coat: Coat, presentation: MODEL.SmackPresentation) -> Coat.FlankContact:
	var focus := hand_world
	if not caressing:
		var cheek := _lower_cheek_query(side, coat, presentation)
		if cheek.is_finite():
			focus = cheek
	var hit := coat.nearest_flank_contact(focus)
	if hit == null:
		return null
	var point_world := hit.point
	var normal := hit.normal
	var local := hit.local
	var radius := _host().smack_zone_radius()
	if radius > 0.0:
		var pony := _host().pony()
		if not is_instance_valid(pony):
			return hit
		var up := Vector3.UP.slide(normal)
		if up.length_squared() < 0.001:
			up = -pony.global_basis.z.slide(normal)
		up = up.normalized()
		var across := up.cross(normal).normalized()
		var angle := randf() * TAU
		var shift := (up * cos(angle) + across * sin(angle)) * (sqrt(randf()) * radius)
		var contact := coat.contact(point_world + shift, normal, C.ignore)
		if contact.source == "flank":
			point_world = contact.point
			normal = contact.normal.normalized()
			local = coat.frame().affine_inverse() * point_world
	hit.point = point_world
	hit.normal = normal
	hit.local = local
	return hit


## World query point for a free-hand smack: the chosen cheek centre offset by the act's settings.
func _lower_cheek_query(side: MODEL.Side, coat: Coat,
		presentation: MODEL.SmackPresentation) -> Vector3:
	var world := coat.cheek_centre(MODEL.side_key(side))
	if not world.is_finite():
		return Vector3.INF
	var back := Vector3.BACK
	var pony := _host().pony()
	if is_instance_valid(pony):
		back = pony.global_basis.z.normalized()
	return world + query_offset(presentation.height_m, presentation.hind_m,
		_host().body_scale(), Vector3.UP, back)
