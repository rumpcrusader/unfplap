extends RefCounted
## The scene's relationship runtime and its bond store, with the runtime already bound. The mod's
## stable ids cross into the game's own spellings here, at the runtime calls. Reads use the game's
## stable bond-state row; the older record copy is kept only for the debug writer that has no
## public write op.

const PONY_ID := preload("../../shared/pony_id.gd")

var _runtime: Node


## One pony's friendship and love ladder as typed names and levels.
class Ladder:
	var friendship_name := ""
	var friendship_level := -1
	var love_name := ""
	var love_level := -1
	## True when the game answered with a row rather than an absent value.
	var found := false
	var friendship_found := false
	var love_found := false

	static func from_dict(row: Dictionary) -> Ladder:
		var out := Ladder.new()
		out.found = not row.is_empty()
		var friend: Variant = row.get("friendship", {})
		if friend is Dictionary:
			out.friendship_found = true
			out.friendship_name = str((friend as Dictionary).get("name", ""))
			out.friendship_level = int((friend as Dictionary).get("level", -1))
		var love: Variant = row.get("love", {})
		if love is Dictionary:
			out.love_found = true
			out.love_name = str((love as Dictionary).get("name", ""))
			out.love_level = int((love as Dictionary).get("level", -1))
		return out


## One pony's stable bond state as typed fields: the game's version-1 read, plus the live anger the
## store computes from her mood. `found` is the runtime's answer, not the truth of any one field.
class BondState:
	var found := false
	var version := 0
	var stage := "acquaintance"
	var committed := false
	var romance_allowed := false
	var love_level := -1
	var love_name := ""
	var love_xp := 0
	var friend_level := 0
	var friend_name := ""
	var trust := 0.0
	var familiarity := 0.0
	var devotion := 0.0
	var welcomes_kiss := false
	var wary := false
	var mood := "neutral"
	var kisses := 0
	var casual := 0
	var committed_intimacy := 0
	var rushed := 0
	var partner_elsewhere := false
	var flings_this_week := 0
	var anger := 0.0

	static func from_dict(row: Dictionary) -> BondState:
		var out := BondState.new()
		out.found = not row.is_empty()
		out.version = int(row.get("version", 0))
		out.stage = str(row.get("stage", "acquaintance"))
		out.committed = bool(row.get("committed", false))
		out.romance_allowed = bool(row.get("romance_allowed", false))
		out.love_level = int(row.get("love_level", -1))
		out.love_name = str(row.get("love_name", ""))
		out.love_xp = int(row.get("love_xp", 0))
		out.friend_level = int(row.get("friend_level", 0))
		out.friend_name = str(row.get("friend_name", ""))
		out.trust = float(row.get("trust", 0.0))
		out.familiarity = float(row.get("familiarity", 0.0))
		out.devotion = float(row.get("devotion", 0.0))
		out.welcomes_kiss = bool(row.get("welcomes_kiss", false))
		out.wary = bool(row.get("wary", false))
		out.mood = str(row.get("mood", "neutral"))
		out.kisses = int(row.get("kisses", 0))
		out.casual = int(row.get("casual", 0))
		out.committed_intimacy = int(row.get("committed_intimacy", 0))
		out.rushed = int(row.get("rushed", 0))
		out.partner_elsewhere = bool(row.get("partner_elsewhere", false))
		out.flings_this_week = int(row.get("flings_this_week", 0))
		return out


## One pony's bond row: the fields the mod writes, with the untouched row kept so a key it does not
## model survives the write back.
class BondRecord:
	var stage := "acquaintance"
	var familiarity := 0.0
	var trust := 0.0
	var together_s := 0.0
	## Her live anger. The game retired the row field and computes this from her current mood, so
	## `record()` fills it from the store's own read and `to_row()` never writes it back.
	var anger := 0.0
	var plan: Dictionary = {}
	var offer: Dictionary = {}
	var cooldowns: Dictionary = {}
	## The untouched row, so a key this record does not model survives the save.
	var rows: Dictionary = {}

	## Read the store's row in place, keeping the untouched keys for the write back.
	func read(row: Dictionary) -> void:
		rows = row.duplicate(true)
		stage = str(row.get("stage", "acquaintance"))
		familiarity = float(row.get("familiarity", 0.0))
		trust = float(row.get("trust", 0.0))
		together_s = float(row.get("together_s", 0.0))
		var stored_plan: Variant = row.get("plan", {})
		plan = stored_plan if stored_plan is Dictionary else {}
		var stored_offer: Variant = row.get("offer", {})
		offer = stored_offer if stored_offer is Dictionary else {}
		var stored_cooldowns: Variant = row.get("cooldowns", {})
		cooldowns = stored_cooldowns if stored_cooldowns is Dictionary else {}

	## The live record as the store's own row; the untouched keys stay in place.
	func to_row() -> Dictionary:
		var row := rows.duplicate(true)
		row["stage"] = stage
		row["familiarity"] = familiarity
		row["trust"] = trust
		row["together_s"] = together_s
		row["plan"] = plan
		row["offer"] = offer
		row["cooldowns"] = cooldowns
		return row


func _init(runtime: Node) -> void:
	_runtime = runtime


func _bound() -> Node:
	return _runtime


## The runtime as the reader takes it: a freed runtime is the same as no runtime.
func _runtime_node() -> Node:
	return _runtime if is_instance_valid(_runtime) else null


## The scene's relationship runtime; null when the scene has none.
func runtime() -> Node:
	return _runtime_node()


## The runtime's bond store; null when it keeps none.
func bonds() -> Object:
	var runtime := _runtime_node()
	if not is_instance_valid(runtime):
		return null
	var bonds: Variant = runtime.get("bonds")
	return bonds as Object if is_instance_valid(bonds) else null


## Her stable bond state through the game's own read; an empty view without a runtime or the op.
func bond_state(id: String) -> BondState:
	var runtime := _runtime_node()
	if not is_instance_valid(runtime) or not runtime.has_method("bond_state") or id.is_empty():
		return BondState.new()
	var game_id := PONY_ID.game_id(id)
	var row: Variant = runtime.call("bond_state", game_id)
	var out := BondState.from_dict(row if row is Dictionary else {})
	out.anger = _anger(bonds(), game_id)
	return out


## Report one completed act through the game's stable note op; false without a runtime or the op.
func note_intimacy(id: String, kind: String = "intimacy") -> bool:
	var runtime := _runtime_node()
	if not is_instance_valid(runtime) or not runtime.has_method("note_intimacy") or id.is_empty():
		return false
	runtime.call("note_intimacy", PONY_ID.game_id(id), kind)
	return true


## Her friendship and love ladder as a typed view; an empty view without a reader.
func ladder(id: String) -> Ladder:
	var runtime := _runtime_node()
	if not is_instance_valid(runtime) or not runtime.has_method("ladder"):
		return Ladder.new()
	var row: Variant = runtime.call("ladder", PONY_ID.game_id(id))
	return Ladder.from_dict(row if row is Dictionary else {})


## Her love stage name, or `?` while no ladder answers.
func love_name(pony: Node, id: String) -> String:
	if not is_instance_valid(pony) or not pony.has_meta("relationship_runtime"):
		return "?"
	var rel: Variant = pony.get_meta("relationship_runtime")
	if not is_instance_valid(rel) or not rel.has_method("ladder"):
		return "?"
	var ladder: Variant = rel.call("ladder", PONY_ID.game_id(id))
	if not ladder is Dictionary:
		return "?"
	var love: Variant = (ladder as Dictionary).get("love", {})
	return str((love as Dictionary).get("name", "?")) if love is Dictionary else "?"


## The bond store a pony carries; null without a runtime or a store.
func bonds_of(pony: Node) -> Object:
	if not is_instance_valid(pony) or not pony.has_meta("relationship_runtime"):
		return null
	var rel: Variant = pony.get_meta("relationship_runtime")
	if not is_instance_valid(rel):
		return null
	var bonds: Variant = rel.get("bonds")
	return bonds as Object if is_instance_valid(bonds) else null


## One bond record through the store's reader, as a typed record.
func record(store: Object, id: String) -> BondRecord:
	var out := BondRecord.new()
	if not is_instance_valid(store) or not store.has_method("record_for"):
		return out
	var game_id := PONY_ID.game_id(id)
	var row: Variant = store.call("record_for", game_id)
	if row is Dictionary:
		out.read(row)
	out.anger = _anger(store, game_id)
	return out


## Whether the store calls one pony romance-eligible; false without its op.
func eligible_for_romance(store: Object, id: String) -> bool:
	if not is_instance_valid(store) or not store.has_method("eligible_for_romance"):
		return false
	return bool(store.call("eligible_for_romance", PONY_ID.game_id(id)))


## Whether the player has chosen friendship only with her, which bars every romantic advance.
## A store without the op answers false, the older behaviour.
func friends_only(store: Object, id: String) -> bool:
	if not is_instance_valid(store) or not store.has_method("friends_only"):
		return false
	return bool(store.call("friends_only", PONY_ID.game_id(id)))


## Whether the store accepts one kind of advance from her; false without its op.
func welcomes(store: Object, id: String, kind: String) -> bool:
	if not is_instance_valid(store) or not store.has_method("welcomes"):
		return false
	return bool(store.call("welcomes", PONY_ID.game_id(id), kind))


## Her live anger from the store's own impression read; zero without the op.
func _anger(store: Object, id: String) -> float:
	if not is_instance_valid(store) or not store.has_method("anger"):
		return 0.0
	return float(store.call("anger", PONY_ID.game_id(id)))


## The store's world day; NAN when it keeps no clock.
func day(store: Object) -> float:
	if not is_instance_valid(store) or not store.has_method("day"):
		return NAN
	var value: Variant = store.call("day")
	return float(value) if value is int or value is float else NAN


## Mark her as met through the store's writer; false without its op.
func mark_met(store: Object, id: String) -> bool:
	if not is_instance_valid(store) or not store.has_method("mark_met"):
		return false
	store.call("mark_met", PONY_ID.game_id(id))
	return true


## Withdraw the bond's standing invitation for one identity; nothing happens without the store's op.
func request_space(id: String) -> void:
	var store := bonds()
	if is_instance_valid(store) and store.has_method("request_space"):
		store.call("request_space", PONY_ID.game_id(id))


## Write a bond record back through the store's own save; false without the store's op.
func save_record(store: Object, id: String, record: BondRecord) -> bool:
	if not is_instance_valid(store) or not store.has_method("_save"):
		return false
	store.call("_save", PONY_ID.game_id(id), record.to_row())
	return true
