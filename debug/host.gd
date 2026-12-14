extends RefCounted
## The debug host: the typed reads every action shares. This is the one debug file that names the
## Act's private types and pose session, so the action files never reach into the act tree. A suite
## may bind its own act, bodies or roster reads before the executor enters the tree.

const BODY := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const WORLD := preload("../world/api.gd")
const ACT := preload("../act/node.gd")
const TYPES := preload("../act/types.gd")
const POSES := preload("../act/pose/session.gd")
const Anatomy := preload("../anatomy/api.gd")
const HEAT := preload("../heat/node.gd")
const BODY_CHANGE_SERVICE := preload("../body_change/api.gd")
const MARES := preload("../mares/api.gd")
const ACT_LOCK := preload("../act_lock/api.gd")
const TAILS := preload("../tails/api.gd")
const DIALOGUE := preload("../dialogue/api.gd")
const HUD := preload("../hud/api.gd")
const STOOL := preload("../stool/api.gd")
const CATALOG := preload("../shared/pose_catalog.gd")
const PLACEMENT := preload("placement.gd")
const DEBUG_PONY := preload("pony.gd")
## The aimed mare: the mare closest to the camera's aim ray, inside this tube and range.
const AIM_RANGE_M := 8.0
const AIM_TUBE_M := 1.5


## The aimed mare, or the one message that says why an action cannot run.
class AimedMare extends RefCounted:
	var pony: Node = null
	var message := ""


## -> the live Act node, or null. A suite may replace this read.
var act := Callable()
## -> the live mare bodies, every one the world reports. A suite may replace this read.
var bodies := Callable()
## (String id) -> bool, the roster's durable act readiness. A suite may replace this read.
var act_ready := Callable()

var body_change: BODY_CHANGE_SERVICE = null
var mares: MARES = null
var act_lock: ACT_LOCK = null
var anatomy: Anatomy = null
var tails: TAILS = null
var hud: HUD = null
var stool: STOOL = null
var dialogue: DIALOGUE = null
## The installed Idle Life entry node, for the deep-stretch action.
var idle_life: Node = null

var _owner: Node = null
var _placement: PLACEMENT = null
## The bound game root and player body the debug actions read directly; set by the executor.
var _game: Node = null
var _player: Node3D = null


## Set by the executor: the handles every action reads through.
func wire(body_change_in: BODY_CHANGE_SERVICE, mares_in: MARES, act_lock_in: ACT_LOCK,
		anatomy_in: Node, hud_in: HUD, stool_in: STOOL,
		dialogue_in: DIALOGUE = null, tails_in: TAILS = null, owner_in: Node = null) -> void:
	body_change = body_change_in
	mares = mares_in
	act_lock = act_lock_in
	anatomy = anatomy_in as Anatomy
	hud = hud_in
	stool = stool_in
	dialogue = dialogue_in
	tails = tails_in
	_owner = owner_in
	_placement = PLACEMENT.new()
	_placement.wire(anatomy, tails, body_change, Callable(self, "live_bodies"))


## The world entered: keep its root for the actions' direct game reads.
func bind_game(game_in: Node) -> void:
	_game = game_in


## The player exists: keep his rig for the actions' direct game reads.
func bind_player(body: Node3D) -> void:
	_player = body


## The bound game root; null outside a world.
func game_root() -> Node:
	return _game if is_instance_valid(_game) else null


## The bound player rig; null before the player or after a world close.
func player() -> Node3D:
	return _player if is_instance_valid(_player) else null


## True while both the game root and the player rig are live in the scene tree.
func player_ready() -> bool:
	return is_instance_valid(_game) and _game.is_inside_tree() \
		and is_instance_valid(_player) and _player.is_inside_tree()


## True while the game's host reports a headset.
func headset() -> bool:
	return is_instance_valid(_game) and _game.get("headset_view") == true


## The live mares as a typed copy; empty outside a world.
func live_mares() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_instance_valid(_game):
		return out
	var list: Variant = _game.get("mares")
	if not list is Array:
		return out
	for node: Variant in list:
		if node is Node3D and is_instance_valid(node):
			out.append(node)
	return out


## The game's inventory node; null when the world has none.
func inventory() -> Node:
	if not is_instance_valid(_game):
		return null
	var node: Variant = _game.get("inventory")
	return node as Node if node is Node and is_instance_valid(node) else null


## The scene's world-context node; null when it has none.
func world_context() -> Node:
	if not is_instance_valid(_game):
		return null
	var node: Variant = _game.get("world_context")
	return node as Node if node is Node and is_instance_valid(node) else null


## The world context's impressions store; null when it has none.
func impressions() -> Node:
	var context := world_context()
	if not is_instance_valid(context):
		return null
	var node: Variant = context.get("impressions")
	return node as Node if node is Node and is_instance_valid(node) else null


## One mod's live state section; empty rows without the game's mods host.
func mod_state(id: String) -> Dictionary:
	var tree: SceneTree = _owner.get_tree() if is_instance_valid(_owner) else null
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	var host: Node = tree.root.get_node_or_null("Mods") if tree != null else null
	if not is_instance_valid(host) or not host.has_method("state"):
		return {}
	var state: Variant = host.call("state", id)
	return state if state is Dictionary else {}


## The owner Node the action tree waits through; null on a bare suite host.
func owner() -> Node:
	return _owner


func tree() -> SceneTree:
	return _owner.get_tree() if is_instance_valid(_owner) else null


func hud_service() -> HUD:
	return hud


func stool_service() -> STOOL:
	return stool


func dialogue_service() -> DIALOGUE:
	return dialogue


## The live placement editor; null before `wire`.
func placement() -> PLACEMENT:
	return _placement


## The live Act node, or null.
func live_act() -> ACT:
	if act.is_valid():
		return act.call() as ACT
	return act_lock.active() as ACT if is_instance_valid(act_lock) else null


func act_live() -> bool:
	return is_instance_valid(live_act())


## The live act's mare node, for the stock idle API and the wheel's act target.
func act_mare_node() -> Node3D:
	var ctx := context()
	if ctx == null or ctx.mare == null or not ctx.mare.live():
		return null
	return ctx.mare.node()


## The Act's typed context, or null when no act is live or the node has none.
func context() -> TYPES.Context:
	var live := live_act()
	return live.context() if is_instance_valid(live) else null


## The Act's mare id, or "" without a live act.
func context_id() -> String:
	var ctx := context()
	return ctx.mare_id if ctx != null else ""


## The live mare bodies the aim and Show data walk. A swap can briefly leave a staging or departing
## body beside the real one with the same identity id; the identity handle's presented body is the
## one the roster means.
func live_bodies() -> Array:
	if bodies.is_valid():
		var list: Variant = bodies.call()
		return list if list is Array else []
	var out: Array = []
	var seen: Dictionary = {}
	for pony: Variant in live_mares():
		if not is_instance_valid(pony) or not pony is Node3D:
			continue
		var handle := BODY.of(pony as Node3D)
		var id := handle.id()
		if id.is_empty() or seen.has(id):
			continue
		if handle.live() and not handle.presented_is(pony as Node3D):
			continue
		seen[id] = true
		out.append(pony)
	return out


func has_body(pony: Node) -> bool:
	if not is_instance_valid(pony):
		return false
	for body: Variant in live_bodies():
		if body == pony:
			return true
	return false


## (String id) -> bool, the roster's durable act readiness.
func is_act_ready(id: String) -> bool:
	if act_ready.is_valid():
		return bool(act_ready.call(id))
	return mares.act_ready(id) if is_instance_valid(mares) else false


## The aimed mare: the closest mare to the camera's aim ray, else nothing.
func aim() -> Node:
	return _aimed_pony(WORLD.camera())


## The aimed mare, or the message that says why an action cannot run.
func aimed_mare() -> AimedMare:
	var out := AimedMare.new()
	var target := aim()
	if not is_instance_valid(target):
		out.message = "No mare under the crosshair."
		return out
	out.pony = target
	return out


## The aimed mare, or a cradled prop in Anon's arms while he is not in pony form.
func _aimed_pony(view: Camera3D) -> Node:
	if not is_instance_valid(player()) or not player_ready():
		return null
	if not PlayerBody.bound().is_pony():
		var reach: Node = WORLD.interactor()
		if is_instance_valid(reach) and reach.get("cradled") == true:
			var held: Variant = reach.get("held")
			if held is Node3D and is_instance_valid(held):
				return held
	if not is_instance_valid(view):
		return null
	var forward := -view.global_basis.z
	var best: Node = null
	var best_perp := INF
	for node: Variant in live_mares():
		if not is_instance_valid(node):
			continue
		var actor: Node3D = node as Node3D
		if actor == null:
			continue
		var at: Vector3 = actor.global_position + Vector3.UP * 0.9
		var delta: Vector3 = at - view.global_position
		var along := forward.dot(delta)
		if along <= 0.0 or along > AIM_RANGE_M:
			continue
		var perp := (delta - forward * along).length()
		if perp > AIM_TUBE_M:
			continue
		if perp < best_perp:
			best_perp = perp
			best = actor
	return best


## The per-mare heat node, or null when the roster has not attached one.
func heat_node(pony: Node) -> HEAT:
	if not is_instance_valid(pony):
		return null
	return pony.get_node_or_null(HEAT.NODE_NAME) as HEAT


func pony_id(pony: Node) -> String:
	return DEBUG_PONY.id(pony)


func is_act_target(pony: Variant) -> bool:
	if not is_instance_valid(pony) or not pony is Node or not is_instance_valid(mares):
		return false
	return mares.eligible(pony as Node, MARES.Target.ACT)


## The form actions' one gate: an installed source is active.
func shape_source_active() -> bool:
	return is_instance_valid(body_change) and body_change.debug_active()


## The face-sit toggle's wheel gate: the live view is one side of the pair.
func facesit_available() -> bool:
	var ctx := context()
	if ctx == null or ctx.pose == null:
		return false
	var view: Variant = ctx.pose.view()
	var id := str(view.id) if view != null else ""
	return id == CATALOG.MISSIONARY or id == CATALOG.BED_FACESIT


## The cowgirl toggle's wheel gate: its pair is live on a desktop human act and the authored pose
## and the rig both answer ready. A released readiness keeps the slot off, as does a missing asset.
func cowgirl_available() -> bool:
	var ctx := context()
	if ctx == null or ctx.pose == null:
		return false
	if ctx.metrics.player_pony or ctx.headset_view:
		return false
	var view: Variant = ctx.pose.view()
	var id := str(view.id) if view != null else ""
	if id != CATALOG.MISSIONARY and id != CATALOG.COWGIRL:
		return false
	var readiness := ctx.pose.readiness()
	if readiness == null:
		return false
	return readiness.asset_verdict(CATALOG.COWGIRL).ok \
		and readiness.rig_verdict(CATALOG.COWGIRL).ok


## The glance toggle's wheel gate: the live view is the standing family.
func glance_available() -> bool:
	var ctx := context()
	return ctx != null and ctx.camera != null and ctx.camera.pose_family() == "standing"


## One pose edge request, answered as the human result the action returns.
func request_pose(target: String) -> String:
	var ctx := context()
	if ctx == null or ctx.pose == null:
		return "No act."
	var result: Variant = ctx.pose.request_pose(target)
	if not result is POSES.PoseResult:
		return "Pose request failed."
	var pose_result := result as POSES.PoseResult
	if not pose_result.ok:
		return "Pose refused: %s." % pose_result.reason
	return "Pose %s: %s." % [target, pose_result.code]
