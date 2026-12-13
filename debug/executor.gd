extends Node
## The debug executor: every Debug block button and wheel slot runs through it, and it collects
## Show data and gates the wheel. The live act is `act_lock.active()`; its state and parts are read
## from the Act's typed context, and the roster answers readiness. The debug facade owns this node
## as its private child and forwards the public surface here.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const Body := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const FACE := preload("res://mods/unfplap/body/face.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("debug/executor")
const ACT_HISTORY := preload("res://mods/unfplap/shared/act_history.gd")
const CYCLE := preload("res://mods/unfplap/shared/cycle.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const ACT := preload("res://mods/unfplap/act/node.gd")
const TYPES := preload("res://mods/unfplap/act/types.gd")
const ANATOMY_CORE := preload("res://mods/unfplap/anatomy/core.gd")
const HEAT := preload("res://mods/unfplap/heat/node.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const BODY_CHANGE_SERVICE := preload("res://mods/unfplap/body_change/api.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const ACT_LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const TAILS := preload("res://mods/unfplap/tails/api.gd")
const POSES := preload("res://mods/unfplap/act/pose/session.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const STOOL := preload("res://mods/unfplap/stool/api.gd")
const TABLE := preload("res://mods/unfplap/debug/table.gd")
const DEBUG_BED := preload("res://mods/unfplap/debug/bed.gd")
const DEBUG_PONY := preload("res://mods/unfplap/debug/pony.gd")
const DEBUG_STRETCH := preload("res://mods/unfplap/debug/idle_stretch.gd")
const DEBUG_WHEEL := preload("res://mods/unfplap/debug/wheel.gd")
const TAIL_HIDE := preload("res://mods/unfplap/debug/tail_hide.gd")
## The debug name action cycles these shipped adult mares, so the lab can test more than one fit
## without a text prompt. Player-named shapes belong to the dialogue path.
const FORM_DEBUG_SHAPES := ["fluttershy", "rarity", "applejack", "pinkie_pie", "twilight_sparkle"]
## The aimed mare: the mare closest to the camera's aim ray, inside this tube and range.
const AIM_RANGE_M := 8.0
const AIM_TUBE_M := 1.5


## The aimed mare, or the one message that says why an action cannot run.
class AimedMare extends RefCounted:
	var pony: Node = null
	var message := ""


## The live act and roster reads. The node builds these itself from the facades in `_ready()`; a
## suite may bind its own before the node enters the tree.
class Host extends RefCounted:
	## -> the live Act node, or null.
	var act := Callable()
	## -> the live mare bodies, every one the world reports.
	var bodies := Callable()
	## (String id) -> bool, the roster's durable act readiness.
	var act_ready := Callable()
	## -> String, the authored pose re-read behind Reload posed base; "" on success.
	var reload_posed_base := Callable()


## The wheel's one target read: the pony to act on, where it came from and whether an act is
## live.
class WheelTarget extends RefCounted:
	var pony: Node = null
	var source := "none"
	var act := false


## The live act and roster reads. Built in `_ready()` unless a suite bound its own.
var host: Host = null
## The handles the buttons act through; `wire()` is the only writer.
var body_change: BODY_CHANGE_SERVICE = null
var mares: MARES = null
var act_lock: ACT_LOCK = null
## The anatomy locator the entry hands in; the placement port resolves one mare node per pony.
var anatomy: ANATOMY_CORE = null
## The tail-seat service; its public reads are the placement editor's tail port.
var tails: TAILS = null
var hud: HUD = null
var stool: STOOL = null
## The process dialogue service, for the prompt rows; optional.
var dialogue: DIALOGUE = null
## The placement editor, built from the anatomy locator the entry hands in. It stays untyped
## because a world service may not preload the config service's private type module.
var _placement = null

var _debug_wheel: DEBUG_WHEEL
## The private tail hide: the bone-chain collapse while `debug_hide_tails` is on.
var _tail_hide: TAIL_HIDE = null
## The installed Idle Life entry node, for the deep-stretch action.
var _idle_life: Node
var _debug_face_index := -1
var _form_shape_index := 0


func _ready() -> void:
	if host == null:
		host = _host()
	_tail_hide = TAIL_HIDE.new()
	_tail_hide.name = "UnfplapTailHide"
	add_child(_tail_hide)
	CHANGE.on_changed(Callable(self, "apply_settings"))


## Set by the entry: the handles every action reads through.
func wire(body_change_in: BODY_CHANGE_SERVICE, mares_in: MARES, act_lock_in: ACT_LOCK,
		anatomy_in: Node, hud_in: HUD, stool_in: STOOL,
		dialogue_in: DIALOGUE = null, tails_in: TAILS = null) -> void:
	body_change = body_change_in
	mares = mares_in
	act_lock = act_lock_in
	anatomy = anatomy_in as ANATOMY_CORE
	tails = tails_in
	hud = hud_in
	stool = stool_in
	dialogue = dialogue_in
	_placement = C.placement_editor(_placement_port())
	# A wire after the node entered the tree rebuilds the reads it would have built in `_ready`.
	if is_inside_tree():
		host = _host()
	assert(body_change != null and mares != null and act_lock != null)
	assert(anatomy != null and stool != null)


## Leave the settings notification as the node leaves the tree; the facade no longer forwards it.
func _exit_tree() -> void:
	CHANGE.off_changed(Callable(self, "apply_settings"))
	_clear_tail_hide()


## A settings edit: the wheel closes when debug mode goes off, and the tail hide follows its switch.
func apply_settings() -> void:
	if not L.enabled:
		close_debug_wheel()
	_push_tail_hide()


## Push the saved hide switch to the private module; the module itself never reads Settings.
func _push_tail_hide() -> void:
	if is_instance_valid(_tail_hide):
		_tail_hide.set_enabled(C.debug_hide_tails)


## The world close and the process exit: restore every hidden chain, keeping the node for a later
## world until shutdown drops it.
func _clear_tail_hide() -> void:
	if is_instance_valid(_tail_hide):
		_tail_hide.set_enabled(false)


## The live act and roster reads the actions need. Every one is a facade read.
func _host() -> Host:
	var built := Host.new()
	built.act = Callable(self, "_live_act")
	built.bodies = Callable(self, "_live_bodies")
	if is_instance_valid(mares):
		built.act_ready = Callable(mares, "act_ready")
	built.reload_posed_base = Callable(POSES, "reload_authored_base")
	return built


## The Host callback: the frame's live Act node, or null without a lock.
func _live_act() -> ACT:
	return act_lock.active() as ACT if is_instance_valid(act_lock) else null


## The live mare bodies the aim, the idle form request and Show data's roster row walk. A swap
## can briefly leave a staging or departing body beside the real one with the same identity id;
## the identity handle's presented body is the one the roster means.
func _live_bodies() -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for pony: Variant in WORLD.mares():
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


## The installed Idle Life entry node, when that mod is on; the deep-stretch action uses it.
func on_idle_life(node: Node) -> void:
	_idle_life = node if node.has_method("play") else null


## Wheel-only: start the stock bed cuddle. The bed, recline and invite sequence runs after this
## returns, so the wheel closes immediately and the debug log carries the detailed result.
func action_bed_cuddle() -> String:
	if not is_instance_valid(WORLD.player_rig()):
		return "Player not ready."
	var aimed := _aimed_mare()
	if not aimed.message.is_empty():
		return aimed.message
	if not is_instance_valid(DEBUG_BED.find_bed()):
		return "No bed found in this house."
	_bed_cuddle_sequence(aimed.pony)
	return "Bed cuddle started for %s." % str(aimed.pony.name)


func _bed_cuddle_sequence(target: Node) -> void:
	var result: String = await DEBUG_BED.invite(self, target)


## Wheel-only: play Idle Life's deep stretch on the live act's pony, else the aimed mare. It
## ignores her posture and a live act, so the idle is forced to the end.
func action_deep_stretch() -> String:
	var target: Node = null
	var ctx := _context(_act())
	if ctx != null and ctx.mare != null and ctx.mare.live():
		target = ctx.mare.node()
	else:
		target = _aim()
	return DEBUG_STRETCH.stretch(_idle_life, target as Node3D)


## Wheel-only: qualify the aimed adult mare for the act gate through the shared debug helper.
func action_sex_ready() -> String:
	var target: Node = _aim()
	if not is_instance_valid(target) or not target is Node3D or not _is_act_target(target):
		return "No adult mare under the crosshair."
	return DEBUG_PONY.sex_ready(self, target as Node3D)


## Debug-only estrus phase controls. The override is session-only and per pony; `cycle_auto`
## clears it and resumes the automatic day/id cycle. A toggle's label follows the target's phase.
func action_toggle_heat() -> String:
	return _debug_cycle_toggle(CYCLE.HEAT)


func action_toggle_diestrus() -> String:
	return _debug_cycle_toggle(CYCLE.DIESTRUS)


func action_cycle_auto() -> String:
	return _debug_cycle_request("")


func _debug_cycle_toggle(phase_name: String) -> String:
	return _apply_cycle(phase_name, true)


## The aimed mare's effective estrus phase, or "" when there is no target.
func debug_cycle_phase() -> String:
	if not is_instance_valid(WORLD.player_rig()):
		return ""
	var aimed := _aimed_mare()
	if not aimed.message.is_empty():
		return ""
	var heat := _heat_node(aimed.pony)
	return heat.phase() if heat != null else ""


func _debug_cycle_request(phase_name: String) -> String:
	return _apply_cycle(phase_name, false)


## Apply one estrus phase to the aimed mare; "" resumes the automatic cycle. The toggle form sends
## a mare already in the phase back to automatic. The override is the shared cycle's debug read and
## the per-mare heat node answers the live phase. The returned string carries the refusal or the
## applied result.
func _apply_cycle(phase_name: String, toggle: bool) -> String:
	if not is_instance_valid(WORLD.player_rig()):
		return "Player not ready."
	var aimed := _aimed_mare()
	if not aimed.message.is_empty():
		return aimed.message
	var phase := phase_name
	var heat := _heat_node(aimed.pony)
	if toggle and heat != null and heat.phase() == phase_name:
		phase = CYCLE.NORMAL
	CYCLE.set_override(DEBUG_PONY.id(aimed.pony), phase)
	if toggle:
		var verb := "cleared" if phase == CYCLE.NORMAL else "forced"
		return "%s %s for %s." % [phase_name.capitalize(), verb, str(aimed.pony.name)]
	var label := "automatic" if phase_name.is_empty() else phase_name
	return "Cycle for %s: %s." % [str(aimed.pony.name), label]


## Debug form actions: the act's own handover when an act is live, the source directly while
## idle. A missing source refuses and does nothing.
func action_form_true() -> String:
	return _form_change_request(true, "")


func action_form_name() -> String:
	var shape := str(FORM_DEBUG_SHAPES[_form_shape_index % FORM_DEBUG_SHAPES.size()])
	_form_shape_index += 1
	return _form_change_request(false, shape)


func action_form_idle() -> String:
	if is_instance_valid(_act()):
		return "Form: the act is already live."
	var source: Variant = _form_source()
	if source == null:
		return "No shape-changing mare."
	if not source.has_method("request_appear") or not bool(source.request_appear()):
		return "She cannot come out now."
	return "She is out or coming."


func _form_change_request(true_form: bool, shape_id: String) -> String:
	var label := "her true form" if true_form else C.char(shape_id).name
	var act := _act()
	if is_instance_valid(act):
		var ctx := _context(act)
		var shape_talk: RefCounted = ctx.shape_talk if ctx != null else null
		if shape_talk == null or not shape_talk.has_method("request"):
			return "Form: the act holds no shape conversation."
		var answer: Variant = shape_talk.call("request", true_form, shape_id, true)
		if answer == null:
			return "Form change refused."
		var message := str(answer.message)
		return message if not message.is_empty() else "Form change refused."
	var body := _form_body()
	if body == null or not is_instance_valid(body_change):
		return "No shape-changing mare."
	var shape := BODY.of(body).shape()
	if shape == null:
		return "No shape-changing mare."
	var started := false
	if true_form:
		started = shape.request_own_form(false)
	else:
		started = shape.request_form(shape_id, false)
	if started:
		return "Changing to %s." % label
	return "She cannot take that form now."


## The aimed mare's body, else a live body an active source handles, for the idle debug request.
func _form_body() -> Node3D:
	var target: Node = _aim()
	if target is Node3D and _shape_source_for(target) != null:
		return target
	for body: Variant in _bodies():
		if body is Node3D and is_instance_valid(body) and _shape_source_for(body) != null:
			return body as Node3D
	return null


## The aimed mare's source, else the first active one. The idle action only needs a source.
func _form_source() -> Variant:
	var target: Node = _aim()
	if is_instance_valid(target):
		var aimed: Variant = _shape_source_for(target)
		if aimed != null:
			return aimed
	if not is_instance_valid(body_change):
		return null
	var active := body_change.active_sources()
	if not active.is_empty():
		return active[0]
	return null


## Debug: re-read the authored pose base in place; a live act takes it on the next frame.
func action_reload_pose() -> String:
	var error := ""
	var ctx := _context(_act())
	if ctx != null and ctx.pose != null:
		var view: Variant = ctx.pose.view()
		error = ctx.pose.reload_authored(str(view.id) if view != null else "")
	else:
		error = _reload_posed_base()
	if not error.is_empty():
		return "Pose reload failed: %s" % error
	return "Reloaded the active posed base."


## Debug: toggle the internal standing_test pose in a live standing act. The edge holds the body;
## the reverse edge returns to standing. Never ends the act.
func action_pose_test_variant() -> String:
	return _toggle_pose(CATALOG.STANDING, CATALOG.STANDING_TEST)


## Debug: toggle the internal bed face-sit in a live missionary act. It has no offer or key: this
## button is the only trigger, and the edge never ends the act.
func action_facesit_variant() -> String:
	return _toggle_pose(CATALOG.MISSIONARY, CATALOG.BED_FACESIT)


## The face-sit toggle's wheel gate: the live view is one side of the pair.
func facesit_available() -> bool:
	var ctx := _context(_act())
	if ctx == null or ctx.pose == null:
		return false
	var view: Variant = ctx.pose.view()
	var id := str(view.id) if view != null else ""
	return id == CATALOG.MISSIONARY or id == CATALOG.BED_FACESIT


## One variant toggle: `from` is the public pose whose edge enters the internal `to`, and the two
## edges are each other's reverse. Only the pose part decides, so both buttons report alike.
func _toggle_pose(from: String, to: String) -> String:
	var ctx := _context(_act())
	if ctx == null or ctx.pose == null:
		return "No act."
	var view: Variant = ctx.pose.view()
	var active := str(view.id) if view != null else ""
	if active.is_empty():
		return "No act."
	if active != from and active != to:
		return "Only in a %s act." % from
	var target := to if active == from else from
	var result: Variant = ctx.pose.request_pose(target)
	if not result is POSES.PoseResult:
		return "Pose request failed."
	var pose_result := result as POSES.PoseResult
	if not pose_result.ok:
		return "Pose refused: %s." % pose_result.reason
	return "Pose %s: %s." % [target, pose_result.code]


## Debug: the Show data action: one tab-indented log block for the aimed mare.
func action_show_data() -> String:
	if not is_instance_valid(WORLD.player_rig()):
		return "Player not ready."
	var aimed := _aimed_mare()
	if not aimed.message.is_empty():
		return aimed.message
	var data := _debug_data(aimed.pony)
	var rows: Array[String] = []
	for section: Variant in data.get("sections", []):
		if not section is Dictionary:
			continue
		var item: Dictionary = section
		rows.append(str(item.get("title", "")))
		for row: Variant in item.get("rows", []):
			rows.append("  " + str(row))
	L.block("DATA " + str(aimed.pony.name), rows)
	return "Data written to the debug log for %s." % str(aimed.pony.name)


## The structured per-mare collector; its `ACT` section exists only for the live act's target.
func _debug_data(target: Node) -> Dictionary:
	var data := {"target": target, "sections": []}
	if not is_instance_valid(target):
		return data
	var id := _debug_pony_id(target)
	var sections: Array = data["sections"]
	sections.append(_debug_section("TARGET", _debug_target_rows(target, id)))
	sections.append(_debug_section("CYCLE", _debug_cycle_rows(target)))
	sections.append(_debug_section("GATE", _debug_gate_rows(target)))
	var act := _act()
	if is_instance_valid(act) and _context_id(act) == id:
		sections.append(_debug_section("ACT", _debug_act_rows(act)))
	sections.append(_debug_section("STOOL", _debug_stool_rows(id)))
	sections.append(_debug_section("HISTORY", _debug_history_rows(target)))
	sections.append(_debug_section("PROMPT", _debug_prompt_rows(target)))
	sections.append(_debug_section("BED", DEBUG_BED.rows(target)))
	return data


func _debug_section(title: String, rows: Array) -> Dictionary:
	var lines: Array[String] = []
	for row: Variant in rows:
		lines.append(str(row))
	return {"title": title, "rows": lines}


func _debug_target_rows(target: Node, id: String) -> Array[String]:
	var state := "none"
	if _context_id(_act()) == id and not id.is_empty():
		state = "live"
	elif _has_body(target):
		state = "idle"
	return ["pony=%s id=%s" % [str(target.name), id if not id.is_empty() else "?"],
		"act=%s" % state]


func _debug_cycle_rows(target: Node) -> Array[String]:
	var heat := _heat_node(target)
	if heat == null:
		return ["no heat node"]
	var phase := heat.phase()
	var override := CYCLE.override_for(_debug_pony_id(target))
	return ["phase=%s override=%s" % [phase, override if not override.is_empty() else "none"],
		"heat=%s" % str(phase == CYCLE.HEAT)]


## The gate the initiators read: the roster's durable readiness, her availability now, the lock,
## the aim read and the pose the posture would ask for.
func _debug_gate_rows(target: Node) -> Array[String]:
	if host == null or not host.act_ready.is_valid():
		return ["no roster"]
	var id := _debug_pony_id(target)
	var ready := bool(host.act_ready.call(id))
	var available := is_instance_valid(target) and BODY.of(target).available()
	var rows: Array[String] = ["act_ready=%s available=%s locked=%s" % [
		str(ready), str(available), str(is_instance_valid(_act()))]]
	var view := WORLD.camera()
	var dist := -1.0
	var dot := -1.0
	if is_instance_valid(view) and target is Node3D:
		var delta: Vector3 = (target as Node3D).global_position + Vector3.UP * 0.9 \
			- view.global_position
		dist = delta.length()
		if dist > 0.001:
			dot = (-view.global_basis.z).dot(delta.normalized())
	var requested := ""
	if target is Node3D:
		requested = Body.of(target).posture()
	var pose := CATALOG.STANDING
	var source := "standing"
	var bed: Variant = null
	if requested == "lie_down":
		pose = CATALOG.MISSIONARY
		source = "already_lying"
		bed = WORLD.bed_under((target as Node3D).global_position)
	rows.append("pose=%s source=%s bed=%s dist=%.2f dot=%.2f" % [
		pose, source, _node_name(bed), dist, dot])
	return rows


func _debug_act_rows(act: ACT) -> Array[String]:
	var ctx := _context(act)
	if ctx == null:
		return ["no context"]
	var view: Variant = ctx.pose.view() if ctx.pose != null else null
	var rows: Array[String] = ["state=%s pose=%s" % [
		str(ctx.live.state), str(view.id) if view != null else ""]]
	var readiness := ctx.readiness
	if readiness != null:
		rows.append("climaxes=%d satisfaction=%.2f" % [
			readiness.climaxes(), readiness.satisfaction()])
	if ctx.body_session != null:
		rows.append("face:")
		for row: Variant in ctx.body_session.debug_face_rows(
				ctx.body_session.face_beat_context()):
			rows.append("  " + str(row))
	if ctx.pose != null and view != null:
		rows.append("pose state:")
		for row: Variant in ctx.pose.diagnostics().state_rows(int(view.pose_state)):
			rows.append("  " + str(row))
	return rows


## The live act's stool part, else the supply counts the footstool service answers.
func _debug_stool_rows(id: String) -> Array[String]:
	if _context_id(_act()) == id and not id.is_empty():
		var ctx := _context(_act())
		var part: RefCounted = ctx.stool if ctx != null else null
		if part == null or not part.has_method("state_text"):
			return ["stool part not built"]
		return [str(part.call("state_text"))]
	if not is_instance_valid(stool):
		return ["stool unavailable"]
	if not is_instance_valid(WORLD.world_root()):
		return ["stool supply unavailable"]
	var store: Object = WORLD.inventory().store()
	if store == null:
		return ["stool supply unavailable"]
	return ["case=%d free=%d owned=%d" % [
		stool.case_count(store), stool.free_slots(store), stool.owned_count(store)]]


## Debug: cycle the game's expression faces on the active act or the aimed mare.
func action_force_act_face() -> String:
	if not is_instance_valid(WORLD.player_rig()):
		return "Player not ready."
	var aimed := _aimed_mare()
	if not aimed.message.is_empty():
		return aimed.message
	var faces: Array = FACE.line_faces().keys()
	if faces.is_empty():
		return "No act face table."
	_debug_face_index = (_debug_face_index + 1) % faces.size()
	var face := str(faces[_debug_face_index])
	var shown := false
	var ctx := _context(_act())
	if ctx != null and ctx.body_session != null \
			and _context_id(_act()) == _debug_pony_id(aimed.pony):
		shown = ctx.body_session.debug_face_force(face)
	if not shown:
		shown = FACE.react(aimed.pony, face, 3.0)
	return "Act face %s: %s%s." % [str(aimed.pony.name), face,
		"" if shown else " (a spoken line owns the face)"]


## The glance toggle's wheel gate: the live view is the standing family.
func glance_available() -> bool:
	var ctx := _context(_act())
	return ctx != null and ctx.camera != null and ctx.camera.pose_family() == "standing"


## Wheel-only: cycle the standing act's over-the-shoulder glance left, right and off. The lean
## action owns the same camera field; this is only a debug trigger for it.
func action_force_glance() -> String:
	var ctx := _context(_act())
	if ctx == null or ctx.camera == null or ctx.camera.pose_family() != "standing":
		return "Only in a standing act."
	var side := str(ctx.camera.forced_glance)
	var next := ""
	if side.is_empty():
		next = "L"
	elif side == "L":
		next = "R"
	ctx.camera.note_forced_glance(next)
	var shown := "off"
	if next == "L":
		shown = "left"
	elif next == "R":
		shown = "right"
	return "Glance %s." % shown


## Debug: clear the aimed mare's long-term act history.
func action_reset_act_history() -> String:
	if not is_instance_valid(WORLD.player_rig()):
		return "Act system not ready."
	var aimed := _aimed_mare()
	if not aimed.message.is_empty():
		return aimed.message
	var id := _debug_pony_id(aimed.pony)
	if id.is_empty():
		return "No relationship id for %s." % str(aimed.pony.name)
	var section: Dictionary = WORLD.mods().state(ACT_HISTORY.MOD_ID).rows
	if not ACT_HISTORY.reset(section, id):
		return "No act history for %s." % str(aimed.pony.name)
	WORLD.mods().save()
	return "Act history cleared for %s." % str(aimed.pony.name)


## The stored act history, as Show data's HISTORY section.
func _debug_history_rows(target: Node) -> Array[String]:
	var id := _debug_pony_id(target)
	var rows: Array[String] = ["pony=%s id=%s" % [
		str(target.name), id if not id.is_empty() else "?"]]
	if id.is_empty():
		rows.append("no relationship id")
		return rows
	var row := ACT_HISTORY.effective_row(WORLD.mods().state(ACT_HISTORY.MOD_ID).rows, id,
		ACT_HISTORY.day_now())
	var acts := int(row.get("acts", 0))
	if acts <= 0 and int(row.get("hurt", 0)) <= 0 and int(row.get("comfort", 0)) <= 0:
		rows.append("no history stored")
		return rows
	rows.append("tier=%s hurt=%d comfort=%d acts=%d good=%d bad=%d neutral=%d" % [
		ACT_HISTORY.tier_name(row), int(row.get("hurt", 0)), int(row.get("comfort", 0)),
		acts, int(row.get("good", 0)), int(row.get("bad", 0)), int(row.get("neutral", 0))])
	rows.append("streaks good=%d bad=%d announced=%d" % [
		int(row.get("streak_good", 0)), int(row.get("streak_bad", 0)),
		int(row.get("announced_tier", 0))])
	var reason_values: Array = row.get("last_reasons", [])
	var reason_text := ",".join(PackedStringArray(reason_values))
	rows.append("last grade=%s quality=%.2f reasons=%s" % [
		str(row.get("last_grade", "")), float(row.get("last_quality", 0.0)), reason_text])
	var text := str(row.get("last_text", "")).strip_edges()
	var wants := str(row.get("last_wants", "")).strip_edges()
	rows.append("last text=%s" % (text if not text.is_empty() else "none"))
	rows.append("wants=%s" % (wants if not wants.is_empty() else "none"))
	var stop_until := float(row.get("stop_until", 0.0))
	var now := Time.get_unix_time_from_system()
	if stop_until > now:
		rows.append("stop_until=%.0fs left (%s)" % [
			stop_until - now, str(row.get("last_stop_kind", ""))])
	var pending := ACT_HISTORY.pending_line(row)
	rows.append("pending=%s" % (pending if not pending.is_empty() else "none"))
	var recent: Variant = row.get("recent", [])
	if recent is Array and not (recent as Array).is_empty():
		rows.append("recent:")
		for entry: Variant in recent:
			if not entry is Dictionary:
				continue
			var item: Dictionary = entry
			var stamp := Time.get_datetime_string_from_unix_time(int(item.get("at", 0.0)), true)
			rows.append("- %s %.2f %s %s" % [
				str(item.get("grade", "")), float(item.get("quality", 0.0)), stamp,
				str(item.get("text", "")).strip_edges()])
	return rows


## The mod-owned parts of the next dialogue request, as Show data's PROMPT section.
func _debug_prompt_rows(target: Node) -> Array[String]:
	var id := _debug_pony_id(target)
	var rows: Array[String] = ["pony=%s id=%s" % [
		str(target.name), id if not id.is_empty() else "?"]]
	if id.is_empty():
		rows.append("no relationship id")
		return rows
	var heat := _heat_node(target)
	if heat != null:
		var cycle_note := CYCLE.prompt_note(heat.phase())
		rows.append("cycle_note: " + (cycle_note if not cycle_note.is_empty() else "none"))
	var history_row := ACT_HISTORY.effective_row(WORLD.mods().state(ACT_HISTORY.MOD_ID).rows,
		id, ACT_HISTORY.day_now())
	var history_note := ACT_HISTORY.prompt_note(history_row)
	rows.append("history_note: " + (history_note if not history_note.is_empty() else "none"))
	if is_instance_valid(dialogue):
		var relationship := dialogue.relationship_note(id, "")
		rows.append("relationship_note: " + (relationship if not relationship.is_empty() else "none"))
	var ctx := WORLD.director().world_context()
	if ctx != null:
		var events := WORLD.story().events(id, 10)
		rows.append("recent events:")
		for event: Variant in events:
			if event is Dictionary:
				var item: Dictionary = event
				rows.append("  %s: %s" % [str(item.get("kind", "")), str(item.get("text", ""))])
		var impressions := WORLD.director().impressions()
		if impressions != null:
			var standing := WORLD.director().standing_line(id)
			if not standing.is_empty():
				rows.append("standing_line: " + standing)
	return rows


func action_give_stool() -> String:
	if not is_instance_valid(WORLD.world_root()):
		return "Act system not ready."
	var briefcase := WORLD.inventory()
	var store := briefcase.store()
	if store == null:
		return "No briefcase."
	var slot := briefcase.grant(store, STOOL.ID, 1)
	if slot < 0:
		return "No room in the briefcase."
	return "Footstool added."


func _debug_pony_id(target: Node) -> String:
	return DEBUG_PONY.id(target)


func action_force_tolerance_warning() -> String:
	return _debug_force_tolerance("warning")


func action_force_tolerance_stop() -> String:
	return _debug_force_tolerance("stop")


## Wheel-only: fill the live act's meter so Progress opens her normal climax on its next step.
func action_force_climax() -> String:
	var ctx := _context(_act())
	if ctx == null or ctx.readiness == null:
		return "No act is active."
	if ctx.climax:
		return "She is already climaxing."
	if not ctx.readiness.force_climax():
		return "She cannot climax now."
	return "Climax triggered for %s." % ctx.display_name()


## The consent part consumes the request on its next tick. It is live only once Progress started
## the act, so a Start-phase press refuses.
func _debug_force_tolerance(kind: String) -> String:
	var act := _act()
	if not is_instance_valid(act):
		return "No act is active."
	var ctx := _context(act)
	var consent: RefCounted = ctx.consent if ctx != null else null
	if consent == null or not consent.has_method("force"):
		return "The act cannot force a neglect warning."
	if not bool(consent.call("force", kind)):
		return "Neglect forcing is only available during a live act."
	return "Neglect %s queued." % kind


## The anatomy and tail operations the placement editor calls, bound once at wire time.
func _placement_port():
	var port := C.placement_port()
	if anatomy != null:
		port.body_fit_id = Callable(self, "_body_fit_id")
	if is_instance_valid(tails):
		port.can_dock = Callable(tails, "can_dock")
		port.can_seat = Callable(tails, "can_seat")
		port.tail_report = Callable(tails, "report")
	port.refresh = Callable(self, "_placement_refresh")
	return port


## The body fit a placement row is keyed by, from the pointed pony's own mare node.
func _body_fit_id(pony: Node) -> String:
	if anatomy == null or not is_instance_valid(pony):
		return ""
	var mare := anatomy.mare(BODY.of(pony))
	return mare.debug_body_fit_id() if mare != null else ""


## Re-apply the edited placement: every presented mare's own node and the tails rows, so a nudge
## settles without waiting for the next settings pass.
func _placement_refresh() -> void:
	if anatomy != null:
		for pony: Variant in _live_bodies():
			var mare := anatomy.mare(BODY.of(pony))
			if mare != null:
				mare.debug_placement_refresh()
	if is_instance_valid(tails):
		tails.refresh_all()


## integration: the config service owns the placement editor; the action names the pony.
func _placement_debug(op: String, value := 0.0) -> String:
	if anatomy == null:
		return "Anatomy service unavailable."
	var target := _aim() as Node3D
	if not is_instance_valid(target):
		return "No placement pony targeted."
	var tail_owned := is_instance_valid(body_change) and body_change.has_tail_placement(target)
	if _placement == null:
		return "Anatomy service unavailable."
	var report: String = _placement.debug(target, op, value, tail_owned)
	if op != "text" and is_instance_valid(body_change):
		body_change.apply_tail_placement(target)
	return report


func action_anatomy_up() -> String:
	return _placement_debug("y", 0.005)


func action_anatomy_down() -> String:
	return _placement_debug("y", -0.005)


func action_anatomy_forward() -> String:
	return _placement_debug("z", 0.005)


func action_anatomy_back() -> String:
	return _placement_debug("z", -0.005)


func action_anatomy_pitch_up() -> String:
	return _placement_debug("pitch", 1.0)


func action_anatomy_pitch_down() -> String:
	return _placement_debug("pitch", -1.0)


func action_anatomy_scale_up() -> String:
	return _placement_debug("scale", 0.02)


func action_anatomy_scale_down() -> String:
	return _placement_debug("scale", -0.02)


func action_tail_seat_up() -> String:
	return _placement_debug("tail_up", 0.005)


func action_tail_seat_down() -> String:
	return _placement_debug("tail_down", 0.005)


func action_tail_dock_up() -> String:
	return _placement_debug("dock_up", 0.005)


func action_tail_dock_down() -> String:
	return _placement_debug("dock_down", 0.005)


func action_tail_dock_scale_up() -> String:
	return _placement_debug("dock_scale_up", 0.05)


func action_tail_dock_scale_down() -> String:
	return _placement_debug("dock_scale_down", 0.05)


func action_tail_seat_forward() -> String:
	return _placement_debug("tail_forward", 0.005)


func action_tail_seat_back() -> String:
	return _placement_debug("tail_back", 0.005)


func action_tail_tilt_left() -> String:
	return _placement_debug("tail_tilt_left", 1.0)


func action_tail_tilt_right() -> String:
	return _placement_debug("tail_tilt_right", 1.0)


func action_placement_reset() -> String:
	return _placement_debug("reset")


func action_placement_show() -> String:
	if anatomy == null:
		return "Anatomy service unavailable."
	var target := _aim() as Node3D
	var report: String = _placement.show(target) if _placement != null else ""
	if is_instance_valid(body_change):
		var custom := str(body_change.tail_placement_report())
		if not custom.is_empty():
			report = custom if report.is_empty() else report + " | " + custom
	return report


## The actions' optional `requires` gate. `shape_source` keeps the form buttons off every surface
## while no shape-changing source is installed; `facesit_pose` keeps the face-sit toggle on its
## live pair.
func shape_source_active() -> bool:
	return is_instance_valid(body_change) and body_change.active()


## The debug wheel is created lazily on the first middle press. The gate here keeps a pack with
## debug off from creating the node at all.
func debug_wheel_input(event: InputEvent) -> bool:
	if not is_instance_valid(_debug_wheel):
		if not L.enabled:
			return false
		if not event is InputEventMouseButton:
			return false
		var button := event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_MIDDLE or not button.pressed:
			return false
		_debug_wheel = DEBUG_WHEEL.new()
		_debug_wheel.name = "UnfplapDebugWheel"
		_debug_wheel.actions = self
		add_child(_debug_wheel)
	return _debug_wheel.handle_input(event)


## A world enter or a world close: a wheel opened on a world that is gone closes with it. A world
## enter also re-applies the saved tail hide, which the previous close turned off.
func on_world(_host: Node) -> void:
	close_debug_wheel()
	_push_tail_hide()


func on_world_closed() -> void:
	close_debug_wheel()
	_clear_tail_hide()


## The process exit: restore the hidden chains and release the private handle with the executor.
func shutdown() -> void:
	_clear_tail_hide()
	_tail_hide = null


func close_debug_wheel() -> void:
	if is_instance_valid(_debug_wheel):
		_debug_wheel.close()


func debug_wheel_act_live() -> bool:
	return is_instance_valid(_act())


## The wheel's open gate: this frame's facts, handed to the facade's one ruled decision.
func debug_wheel_allowed() -> bool:
	var tree := get_tree()
	var viewport: Viewport = get_viewport() if tree != null else null
	var focus: Control = viewport.gui_get_focus_owner() if viewport != null else null
	return TABLE.wheel_gate(L.enabled,
		DisplayServer.get_name() == "headless",
		WORLD.ready(),
		tree != null and tree.paused, WORLD.headset_view(), DisplayServer.window_is_focused(),
		Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, WORLD.menu_open(),
		focus is LineEdit or focus is TextEdit,
		Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))


## The wheel's target: the active act's mare while an act runs, else the aimed mare.
func debug_wheel_context() -> WheelTarget:
	var out := WheelTarget.new()
	var ctx := _context(_act())
	if ctx != null:
		out.act = true
		if ctx.mare != null and ctx.mare.live():
			out.pony = ctx.mare.node()
			out.source = "act"
		return out
	var target: Node = _aim()
	if is_instance_valid(target):
		out.pony = target
		out.source = "aimed"
	return out


## Run a wheel action and show its result as a toast, keeping the block in the log.
func debug_wheel_action(name: String) -> String:
	var result := TABLE.run(name, self)
	if not result.is_empty() and is_instance_valid(hud):
		hud.toast(result, 3.0)
	return result


## The aimed mare: the closest mare to the camera's aim ray, else nothing.
func _aim() -> Node:
	return _aimed_pony(WORLD.camera())


## The aimed mare, or the message that says why an action cannot run.
func _aimed_mare() -> AimedMare:
	var out := AimedMare.new()
	var target: Node = _aim()
	if not is_instance_valid(target):
		out.message = "No mare under the crosshair."
		return out
	out.pony = target
	return out


## The aimed mare, or a cradled prop in Anon's arms while he is not in pony form.
func _aimed_pony(view: Camera3D) -> Node:
	if not is_instance_valid(WORLD.player_rig()) or not WORLD.ready():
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
	for node: Variant in WORLD.mares():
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


## The live Act node, or null.
func _act() -> ACT:
	if host == null or not host.act.is_valid():
		return null
	return host.act.call() as ACT


## The Act's typed context, or null when no act is live or the node has none.
func _context(act: ACT) -> TYPES.Context:
	if not is_instance_valid(act):
		return null
	return act.context()


## The Act's mare id, or "" without a live act.
func _context_id(act: ACT) -> String:
	var ctx := _context(act)
	return ctx.mare_id if ctx != null else ""


## The per-mare heat node, or null when the roster has not attached one.
func _heat_node(pony: Node) -> HEAT:
	if not is_instance_valid(pony):
		return null
	return pony.get_node_or_null(HEAT.NODE_NAME) as HEAT


## The live mare bodies the aim and the idle form request walk.
func _bodies() -> Array:
	if host == null or not host.bodies.is_valid():
		return []
	var list: Variant = host.bodies.call()
	return list if list is Array else []


func _has_body(pony: Node) -> bool:
	if not is_instance_valid(pony):
		return false
	for body: Variant in _bodies():
		if body == pony:
			return true
	return false


func _is_act_target(pony: Variant) -> bool:
	if not is_instance_valid(pony) or not pony is Node or not is_instance_valid(mares):
		return false
	return mares.eligible(pony as Node, MARES.Target.ACT)


func _reload_posed_base() -> String:
	if host == null or not host.reload_posed_base.is_valid():
		return "no pose loader"
	return str(host.reload_posed_base.call())


func _shape_source_for(pony: Node) -> Variant:
	if not is_instance_valid(body_change) or not pony is Node3D:
		return null
	return body_change.source_for(pony as Node3D)


func _node_name(value: Variant) -> String:
	return str((value as Node).name) if value is Node and is_instance_valid(value) else "none"
