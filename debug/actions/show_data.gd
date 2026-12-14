extends "res://mods/unfplap/debug/action.gd"
## The aimed mare's target, cycle, gate, act, stool, history, prompt and bed rows in one log
## entry.
const HOST := preload("res://mods/unfplap/debug/host.gd")
const ACT := preload("res://mods/unfplap/act/node.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const ACT_HISTORY := preload("res://mods/unfplap/shared/act_history.gd")
const CYCLE := preload("res://mods/unfplap/shared/cycle.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const DEBUG_BED := preload("res://mods/unfplap/debug/bed.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("debug/actions/show_data")


func run(host: HOST) -> String:
	if not is_instance_valid(host.player()):
		return "Player not ready."
	var aimed := host.aimed_mare()
	var target: Node = aimed.pony
	if not is_instance_valid(target):
		target = _act_target(host)
	if not is_instance_valid(target):
		return aimed.message
	var data := _data(host, target)
	var rows: Array[String] = []
	for section: Variant in data.get("sections", []):
		if not section is Dictionary:
			continue
		var item: Dictionary = section
		rows.append(str(item.get("title", "")))
		for row: Variant in item.get("rows", []):
			rows.append("  " + str(row))
	L.block("DATA " + str(target.name), rows)
	return "Data written to the debug log for %s." % str(target.name)


## The live act's own mare, so the Act page can print her rows even when the crosshair is on the
## bed instead of her. The aimed mare still wins when there is one.
func _act_target(host: HOST) -> Node:
	var act := host.live_act() as ACT
	if not is_instance_valid(act):
		return null
	var ctx: Variant = act.context()
	if ctx == null or ctx.mare == null:
		return null
	return (ctx.mare as BODY).debug_node()


## The structured per-mare collector; its `ACT` section exists only for the live act's target.
func _data(host: HOST, target: Node) -> Dictionary:
	var data := {"target": target, "sections": []}
	if not is_instance_valid(target):
		return data
	var id := host.pony_id(target)
	var sections: Array = data["sections"]
	sections.append(_section("TARGET", _target_rows(host, target, id)))
	sections.append(_section("CYCLE", _cycle_rows(host, target)))
	sections.append(_section("GATE", _gate_rows(host, target)))
	var act := host.live_act()
	if is_instance_valid(act) and host.context_id() == id:
		sections.append(_section("ACT", _act_rows(act)))
	sections.append(_section("STOOL", _stool_rows(host, id)))
	sections.append(_section("HISTORY", _history_rows(host, target)))
	sections.append(_section("PROMPT", _prompt_rows(host, target)))
	sections.append(_section("BED", DEBUG_BED.rows(host.player(), target)))
	return data


func _section(title: String, rows: Array) -> Dictionary:
	var lines: Array[String] = []
	for row: Variant in rows:
		lines.append(str(row))
	return {"title": title, "rows": lines}


func _target_rows(host: HOST, target: Node, id: String) -> Array[String]:
	var state := "none"
	if host.context_id() == id and not id.is_empty():
		state = "live"
	elif host.has_body(target):
		state = "idle"
	return ["pony=%s id=%s" % [str(target.name), id if not id.is_empty() else "?"],
		"act=%s" % state]


func _cycle_rows(host: HOST, target: Node) -> Array[String]:
	var heat := host.heat_node(target)
	if heat == null:
		return ["no heat node"]
	var phase := heat.phase()
	var override := CYCLE.override_for(host.pony_id(target))
	return ["phase=%s override=%s" % [phase, override if not override.is_empty() else "none"],
		"heat=%s" % str(phase == CYCLE.HEAT)]


## The gate the initiators read: the roster's durable readiness, her availability now, the lock,
## the aim read and the pose the posture would ask for.
func _gate_rows(host: HOST, target: Node) -> Array[String]:
	var id := host.pony_id(target)
	var ready := host.is_act_ready(id)
	var available := is_instance_valid(target) and BODY.of(target).available()
	var rows: Array[String] = ["act_ready=%s available=%s locked=%s" % [
		str(ready), str(available), str(host.act_live())]]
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
		requested = BODY.of(target).posture()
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


func _act_rows(act: ACT) -> Array[String]:
	var ctx := act.context()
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
		for row: Variant in ctx.body_session.debug_face_rows():
			rows.append("  " + str(row))
		for row: Variant in ctx.body_session.debug_impact_rows():
			rows.append("  " + str(row))
	if ctx.pose != null and view != null:
		var diagnostics: Variant = ctx.pose.debug_diagnostics()
		rows.append("pose state:")
		for row: Variant in diagnostics.debug_state_rows(int(view.pose_state)):
			rows.append("  " + str(row))
		rows.append("contact:")
		for row: Variant in diagnostics.debug_contact_rows():
			rows.append("  " + str(row))
		rows.append("gaze:")
		for row: Variant in diagnostics.debug_gaze_rows():
			rows.append("  " + str(row))
		var act_body: Variant = ctx.pose.act_body()
		if act_body != null and bool(act_body.live()):
			rows.append("anon eye=%s mouth=%s body=%s" % [
				str(act_body.eye_transform()), str(act_body.mouth_point()),
				str(act_body.transform())])
	if ctx.anatomy_stage != null:
		rows.append("shell:")
		for row: Variant in ctx.anatomy_stage.debug_shape_rows():
			rows.append("  " + str(row))
	return rows


## The live act's stool part, else the supply counts the footstool service answers.
func _stool_rows(host: HOST, id: String) -> Array[String]:
	if host.context_id() == id and not id.is_empty():
		var ctx := host.context()
		var part := ctx.stool if ctx != null else null
		if part == null:
			return ["stool part not built"]
		return [part.debug_state_text()]
	var stool := host.stool_service()
	if not is_instance_valid(stool):
		return ["stool unavailable"]
	if not is_instance_valid(host.game_root()):
		return ["stool supply unavailable"]
	var inventory := host.inventory()
	if not is_instance_valid(inventory):
		return ["stool supply unavailable"]
	var held: Variant = inventory.get("inventory")
	if not held is Object or not is_instance_valid(held):
		return ["stool supply unavailable"]
	var store := held as Object
	return ["case=%d free=%d owned=%d" % [
		stool.case_count(store), stool.free_slots(store), stool.owned_count(store)]]


func _history_rows(host: HOST, target: Node) -> Array[String]:
	var id := host.pony_id(target)
	var rows: Array[String] = ["pony=%s id=%s" % [
		str(target.name), id if not id.is_empty() else "?"]]
	if id.is_empty():
		rows.append("no relationship id")
		return rows
	var row := ACT_HISTORY.effective_row(host.mod_state(ACT_HISTORY.MOD_ID), id,
		ACT_HISTORY.day_now())
	var acts := int(row.get("acts", 0))
	if acts <= 0 and int(row.get("hurt", 0)) <= 0 and int(row.get("comfort", 0)) <= 0:
		rows.append("no history stored")
		return rows
	rows.append("tier=%s hurt=%d comfort=%d acts=%d good=%d bad=%d neutral=%d" % [
		_tier_name(row), int(row.get("hurt", 0)), int(row.get("comfort", 0)),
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


## The stored tier's name; the tier's own thresholds stay in the history module.
static func _tier_name(row: Dictionary) -> String:
	match ACT_HISTORY.tier_index(row):
		3:
			return "withdrawn"
		2:
			return "hurt"
		1:
			return "uneasy"
		_:
			return "steady"


## The mod-owned parts of the next dialogue request, as Show data's PROMPT section.
func _prompt_rows(host: HOST, target: Node) -> Array[String]:
	var id := host.pony_id(target)
	var rows: Array[String] = ["pony=%s id=%s" % [
		str(target.name), id if not id.is_empty() else "?"]]
	if id.is_empty():
		rows.append("no relationship id")
		return rows
	var heat := host.heat_node(target)
	if heat != null:
		var cycle_note := CYCLE.prompt_note(heat.phase())
		rows.append("cycle_note: " + (cycle_note if not cycle_note.is_empty() else "none"))
	var history_row := ACT_HISTORY.effective_row(host.mod_state(ACT_HISTORY.MOD_ID),
		id, ACT_HISTORY.day_now())
	var history_note := ACT_HISTORY.prompt_note(history_row)
	rows.append("history_note: " + (history_note if not history_note.is_empty() else "none"))
	var dialogue := host.dialogue_service()
	if is_instance_valid(dialogue):
		var relationship := dialogue.relationship_note(id, "")
		rows.append("relationship_note: " + (relationship if not relationship.is_empty() else "none"))
	var context := host.world_context()
	if context != null:
		var events: Array = []
		if context.has_method("events_for"):
			var raw_events: Variant = context.call("events_for", id, 10)
			if raw_events is Array:
				events = raw_events
		rows.append("recent events:")
		for event: Variant in events:
			if event is Dictionary:
				var item: Dictionary = event
				rows.append("  %s: %s" % [str(item.get("kind", "")), str(item.get("text", ""))])
		var impressions := host.impressions()
		if impressions != null and impressions.has_method("standing_line"):
			var standing := str(impressions.call("standing_line", id))
			if not standing.is_empty():
				rows.append("standing_line: " + standing)
	return rows


func _node_name(value: Variant) -> String:
	return str((value as Node).name) if value is Node and is_instance_valid(value) else "none"
