extends RefCounted
## The act's footstool part: the reach rule, the case loans, the stack lifetime and the item
## return. One per act, created from the world stool service and released in Finish.

const ANATOMY := preload("res://mods/unfplap/anatomy/core.gd")
const Anatomy := preload("../anatomy/mare/node.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const Body := preload("../body/handle.gd")
const PlayerBody := preload("../body/player_body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/stool")
const SERVICE := preload("res://mods/unfplap/stool/api.gd")
const PROP := preload("res://mods/unfplap/stool/prop.gd")

## The world-scope stool facade the session creates this handle from. It holds the settings reads
## and the pure/item calls.
var facade: SERVICE = null
## The act's stable body and player handles; a swap re-points them.
var body: Body = null
var player: PlayerBody = null
## The world anatomy API; the Anon part comes from its handle.
var anatomy: ANATOMY = null

## Live act state.
var active := false
var lifted := false
var count := 0
var height_m := 0.0
var floor_y := 0.0
## The placed stack record and its body, kept for the release.
var prop: PROP.Stack = null
var node: Node3D = null
var tokens: Array[String] = []
var slots: Array[int] = []


## Bind the scene nodes for this act. The runtime refreshes them on every access, so a suite can
## build a runtime without entering the tree.
func bind(facade_node: SERVICE, body_in: Body, player_in: PlayerBody,
		anatomy_api: ANATOMY) -> void:
	facade = facade_node
	body = body_in
	player = player_in
	anatomy = anatomy_api


## A body swap re-points the same stack at the new body; the live stack state is unchanged.
func rebind(body_in: Body, player_in: PlayerBody, anatomy_api: ANATOMY) -> void:
	body = body_in
	player = player_in
	anatomy = anatomy_api


## Her opening from the presented body's anatomy attachment, the same read the player initiator
## uses; INF when the attachment is absent.
func _entrance_point() -> Vector3:
	if body == null or not body.live():
		return Vector3.INF
	var node := body.find_attachment(Anatomy.NODE_NAME) as Anatomy
	return node.entrance_point() if node != null else Vector3.INF


## Whether the footstool rule can apply at all: standing desktop human Anon, the feature and the
## anatomy controller online.
func applies() -> bool:
	if facade == null:
		return false
	if not C.standing_stool:
		return false
	if C.anatomy_mode == "never":
		return false
	if not WORLD.ready():
		return false
	if body == null or not body.live() or player == null or not player.live():
		return false
	if player.is_pony():
		return false
	if WORLD.headset_view():
		return false
	if anatomy == null:
		return false
	return anatomy.anon().showing() or _entrance_point().is_finite()


## The live vertical gap: her opening above her hooves against his part above his feet.
## Returns NAN when either body or the anatomy is unavailable.
func gap_m() -> float:
	if not applies():
		return NAN
	var anon := anatomy.anon()
	if not anon.prepare():
		return NAN
	var opening := _entrance_point()
	var part := anon.root_now()
	if not opening.is_finite() or not part.is_finite():
		return NAN
	return facade.gap(opening.y, body.position().y, part.y,
		player.rig_transform().origin.y)


func needed_count() -> int:
	var gap := gap_m()
	if not is_finite(gap) or facade == null:
		return 0
	return maxi(0, facade.needed_count(gap))


func required() -> bool:
	return needed_count() > 0


func case_count() -> int:
	var store := inventory_store()
	if facade == null or store == null:
		return 0
	if not facade.writable(store):
		return 0
	return maxi(0, facade.case_count(store))


func state_text() -> String:
	var store := inventory_store()
	var anatomy_ok := anatomy != null
	var opening := Vector3.INF
	if anatomy_ok and body != null and body.live():
		opening = _entrance_point()
	var anon := anatomy.anon() if anatomy != null else null
	var part := Vector3.ZERO
	var part_ok := false
	if anon != null and anon.prepare():
		var value := anon.root_now()
		if value.is_finite():
			part = value
			part_ok = true
	var hoof_y := body.position().y if body != null else 0.0
	var foot_y := player.rig_transform().origin.y if player != null else 0.0
	var gap := NAN
	if anatomy_ok and part_ok and facade != null and body != null and body.live() \
			and player != null and player.live():
		gap = facade.gap(opening.y, hoof_y, part.y, foot_y)
	var threshold := 0.20
	var height := 0.20
	if facade != null:
		threshold = facade.threshold_m()
		height = facade.height_m()
	var need := needed_count()
	var gap_text := "n/a" if not is_finite(gap) else "%.3f" % gap
	var owned := 0
	var free := 0
	if facade != null and store != null:
		owned = facade.owned_count(store)
		free = facade.free_slots(store)
	return "pony=%s applies=%s anatomy=%s part=%s her_opening=%.3f her_hoof=%.3f her_bits=%.3f his_root=%.3f his_feet=%.3f his_bits=%.3f floor_delta=%.3f gap=%s threshold=%.3f height=%.3f required=%s need=%d active=%s count=%d case=%d owned=%d free=%d" % [
		body.display_name() if body != null and body.live() else "?",
		str(applies()), str(anatomy_ok), str(part_ok),
		opening.y, hoof_y, opening.y - hoof_y, part.y, foot_y, part.y - foot_y,
		hoof_y - foot_y, gap_text, threshold, height, str(required()),
		need, str(active), count, case_count(), owned, free]


## Check out the case units the start needs. A short or unwritable case returns false and gives
## back what it already took; a gap beyond the available stack is never bypassed, it blocks.
func take_items(need: int) -> bool:
	var take := maxi(1, need)
	tokens.clear()
	slots.clear()
	var store := inventory_store()
	if facade == null or store == null or not facade.writable(store):
		return false
	var briefcase := WORLD.inventory()
	for _i: int in take:
		var slot := facade.case_slot(store)
		if slot < 0:
			release()
			return false
		var token := briefcase.take(store, slot)
		if token.is_empty():
			release()
			return false
		tokens.append(token)
		slots.append(slot)
	count = take
	active = true
	L.debug("items taken count=%d", [take])
	return true


## Build the stack under the standing spot and return the raised player target. The runtime owns
## the spot; this only places the prop and reports the lift. Step-up is the act start, and the exit
## lowers the player in one cut, so no step animation runs.
func place(target: Vector3, yaw: float, floor: float) -> Vector3:
	if not active or facade == null:
		return target
	# A re-placement on the same act (a resume or a revised size) replaces the stack instead of
	# overwriting the handle and leaking the old prop.
	if prop != null and facade != null:
		facade.free_prop(prop)
		prop = null
		node = null
	elif is_instance_valid(node):
		node.queue_free()
		node = null
	# A failed replacement must not leave the previous stack's lift state behind.
	height_m = 0.0
	floor_y = 0.0
	lifted = false
	var step := facade.height_m()
	var ignore: PhysicsBody3D = null
	if body != null:
		ignore = body.collision()
	var built := facade.build_prop(facade, Vector3(target.x, floor, target.z), yaw,
		count, step, ignore)
	if built != null and is_instance_valid(built.node):
		prop = built
		node = built.node
		height_m = built.height
		floor_y = floor
		lifted = true
		L.debug("placed count=%d height=%.3f floor=%.3f at=%s", [
			count, height_m, floor, str(Vector3(target.x, floor, target.z))])
		return Vector3(target.x, floor + height_m + 0.005, target.z)
	L.debug("placement failed at=%s", [str(Vector3(target.x, floor, target.z))])
	return target


## Remove the act prop and put every case item back. Every exit path calls this.
func release() -> void:
	var was_active := active or not tokens.is_empty()
	if prop != null and facade != null:
		facade.free_prop(prop)
	elif is_instance_valid(node):
		node.queue_free()
	prop = null
	node = null
	if lifted and player != null:
		var at := player.rig_transform()
		var floor := floor_y
		var candidate := floor_y_at(Vector3(at.origin.x, at.origin.y + 0.2, at.origin.z), player)
		if is_finite(candidate) and absf(candidate - floor_y) < 0.5:
			floor = candidate
		at.origin = Vector3(at.origin.x, floor + 0.002, at.origin.z)
		player.set_rig_transform(at)
		player.set_velocity(Vector3.ZERO)
		player.reset_physics_interpolation()
		L.debug("lowered player floor=%.3f", [floor])
	if not tokens.is_empty():
		var briefcase := WORLD.inventory()
		var store := inventory_store()
		for i: int in tokens.size():
			var token := tokens[i]
			var slot := slots[i] if i < slots.size() else -1
			var returned := false
			if store != null:
				returned = briefcase.put(store, token, slot)
				if not returned:
					returned = briefcase.put(store, token, -1)
			if returned:
				L.debug("returned count=%d/%d slot=%d", [i + 1, tokens.size(), slot])
			else:
				# With no world transform the loan is restored into the case the next time it
				# opens; a save mid-act restores loans but does not resume the act.
				L.debug("item restore pending token=%s", [token])
		tokens.clear()
		slots.clear()
	if was_active:
		L.debug("released")
	active = false
	lifted = false
	count = 0
	height_m = 0.0
	floor_y = 0.0


## A fresh start: release anything a failed previous start left behind.
func reset() -> void:
	if active or not tokens.is_empty() or is_instance_valid(node):
		release()
	active = false
	lifted = false
	tokens.clear()
	slots.clear()
	count = 0
	prop = null
	node = null
	height_m = 0.0
	floor_y = 0.0


## The floor under a standing spot. The player is excluded so his own capsule cannot answer.
func floor_y_at(at: Vector3, player: PlayerBody) -> float:
	if facade != null:
		return facade.floor_y_at(at, player)
	return NAN


func inventory_store() -> Object:
	return WORLD.inventory().store()



