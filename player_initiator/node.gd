extends Node
## The player's proposal path: what a press would start,
## where it is, and the hint. No one else writes the idle hint, and no act begins here: the press
## only assembles one typed start request and hands it to the lock.
##
## The target filter is one pipeline because its cases are mutually exclusive by definition:
## bed-side (human Anon beside a pony), lying (AnonPony) and standing (behind her rump). There is
## no venue service and no shared target service; behaviour lives here.
##
## Two paths lead to the same start. The idle act key reads the target fresh here; a new line Anon
## says to the mare the director has latched onto is turned into one decision request here too, and
## her answer walks the same gate, the same scene read and the same lock call.
##
## The seated Q hold is the act's input shield while an act lives, because the game rebuilds the
## flag from the physical key every frame. This node owns the idle value: it takes the value before
## the lock call and writes it back on the first frame the lock is free, so a start that aborts
## before the act takes the hold still restores what the game had.

const ActLock := preload("res://mods/unfplap/act_lock/api.gd")
const Mares := preload("res://mods/unfplap/mares/api.gd")
const Hud := preload("res://mods/unfplap/hud/api.gd")
const Dialogue := preload("res://mods/unfplap/dialogue/api.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const PlayerBody := preload("../body/player_body.gd")
const ACT_KEYS := preload("res://mods/unfplap/shared/act_keys.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const PLACE := preload("place.gd")
const TARGET := preload("target.gd")
const OFFER := preload("offer.gd")

## The name the entry parents it under.
const NODE_NAME := "UnfplapPlayerInitiator"
## This mod's registry id, for the act key's input claim.
const MOD_ID := "unfplap"
## The idle hint's cadence. A press reads the target fresh, so this only bounds the hint work.
const HINT_POLL_S := 0.1
## The words the idle hint shows beside the act key.
const OFFER_HINT := "Make love"
## The standing reach's blocked note when Anon's case has no footstool.
const NEEDS_STOOL_HINT := "Needs a footstool"

static var C := preload("res://mods/unfplap/config/api.gd").CFG

var _lock: ActLock
var _mares: Mares
var _hud: Hud
var _dialogue: Dialogue
var _poll_left := 0.0
var _hint_text := ""
var _hint_key := ""
## The one forming offer: the mare it answers and the decision request, empty when nothing is
## forming. Its epoch names the request's scope, so a reply that outlives the request is filed
## under a scope this node never reads again. The typed ask is built with the request, never per
## frame, because a forming offer is re-asked every physics step.
var _offer_mare: Node3D = null
var _offer_request: Dictionary = {}
var _offer_ask: Dialogue.ReasonRequest = null
var _offer_epoch := 0
## The seated player's Q value from before the lock call, and whether this node still owes it back.
var _q_idle_owned := false
var _q_idle := false


func _init(lock: ActLock, mares: Mares, hud: Hud, dialogue: Dialogue = null) -> void:
	_lock = lock
	_mares = mares
	_hud = hud
	_dialogue = dialogue


func _ready() -> void:
	PLACE.warm()
	_install_action()
	CHANGE.on_changed(_install_action)
	WORLD.mods().claim_input(MOD_ID, String(ACT_KEYS.ACTION), Callable(self, "_on_start_claim"),
		0, "act key")


func _exit_tree() -> void:
	CHANGE.off_changed(_install_action)
	WORLD.mods().release_input(MOD_ID, String(ACT_KEYS.ACTION))
	if InputMap.has_action(ACT_KEYS.ACTION):
		InputMap.erase_action(ACT_KEYS.ACTION)
	# The forming offer dies with the node; its epoch advances here too, so a reply already asked
	# for is filed under a scope nothing reads again. The Q value is this node's alone, so it is
	# paid back here even mid-act, where the shield would otherwise be the last writer.
	_drop_offer()
	_pay_idle_q()


## The act key is one mod-owned action, rebuilt from the captured keycode. Making it a real action
## is what lets the game's typing guard stash it in a text field; the claim stays keyed to the
## action name, so a rebind needs no new registration.
func _install_action() -> void:
	if InputMap.has_action(ACT_KEYS.ACTION):
		InputMap.action_erase_events(ACT_KEYS.ACTION)
	else:
		InputMap.add_action(ACT_KEYS.ACTION)
	var event := InputEventKey.new()
	event.physical_keycode = ACT_KEYS.code(int(C.act_key))
	InputMap.action_add_event(ACT_KEYS.ACTION, event)


func _physics_process(dt: float) -> void:
	PERF.begin("player_physics")
	_restore_idle_q()
	if _lock == null or _lock.locked():
		_drop_offer()
		_clear_hint()
		_poll_left = 0.0
	elif not WORLD.ready() or WORLD.menu_open():
		_drop_offer()
		_clear_hint()
	else:
		PERF.begin("player_offer")
		_offer_step()
		PERF.end("player_offer")
		_poll_left -= dt
		if _poll_left <= 0.0:
			PERF.begin("player_hint")
			_poll_left = HINT_POLL_S
			var proposal := _target()
			_write_hint(_hint_text_for(proposal), _hint_key_for(proposal))
			PERF.end("player_hint")
	PERF.end("player_physics")


## The act key's one press route. The registry asks it only for a press matching the action and
## never while a text field has focus; true means the press became the start, so it is consumed.
func _on_start_claim(_event: InputEvent) -> bool:
	PERF.begin("player_input")
	var started := try_start()
	PERF.end("player_input")
	return started


## The act key's one press entry: a fresh target read, the blocked note, or the start request.
## True only when the lock accepted the request.
func try_start() -> bool:
	if not _press_allowed():
		return false
	var proposal := _target()
	if proposal == null:
		_toast("There is nothing to start here.")
		_clear_hint()
		return false
	if not proposal.playable():
		_toast(_stool_find_hint(proposal.blocked_need))
		return false
	if not _start(proposal.row, proposal.pose, proposal.source, proposal.bed,
			WORLD.is_private(proposal.mare)):
		return false
	_clear_hint()
	return true


## One offer frame: take the line the dialogue is holding for his addressee, and keep re-asking its
## decision until it answers. A request that answers is spent whether it proposes or not; a null
## answer only means the call is still out.
func _offer_step() -> void:
	if not is_instance_valid(_dialogue):
		return
	var mare := _dialogue.target_mare()
	var line := ""
	if is_instance_valid(mare):
		line = _dialogue.take_player_line(mare)
	if not line.is_empty():
		_drop_offer()
		_form_offer(mare, line)
	if _offer_request.is_empty():
		return
	if not is_instance_valid(_offer_mare):
		_drop_offer()
		return
	var epoch := _offer_epoch
	var reply := _dialogue.reason(_offer_ask)
	if epoch != _offer_epoch:
		return
	if reply == null:
		return
	var target := _offer_mare
	_drop_offer()
	if reply.failed or not reply.proposes or reply.pose.is_empty():
		return
	_start_offer(target, reply.pose)


## Build the request one line asks for: her stable id, the rows the live form and view allow, and
## the two notes the instruction reasons from. No rows or no id means the line asks nothing.
func _form_offer(mare: Node3D, line: String) -> void:
	var id := PONY_ID.of(mare)
	if id.is_empty():
		return
	var form := "pony" if PlayerBody.bound().is_pony() else "human"
	var view := "vr" if WORLD.headset_view() else "desktop"
	var rows := OFFER.rows(form, view)
	if rows.is_empty():
		return
	var context := {
		"pony": id,
		"relation": _dialogue.relationship_note(id, ""),
		"history": _dialogue.history_note(id),
	}
	_offer_mare = mare
	_offer_request = OFFER.payload(id, "anon_offer:%s:%d" % [id, _offer_epoch], line, rows, context)
	_offer_ask = Dialogue.ReasonRequest.of(_offer_request)


## Drop the offer that is still forming. The epoch advances so a reply already in flight is filed
## under a scope nothing reads again.
func _drop_offer() -> void:
	if _offer_request.is_empty():
		return
	_offer_request = {}
	_offer_ask = null
	_offer_mare = null
	_offer_epoch += 1


## Her proposal becomes the request a press makes: the same gate, the same one-pose scene read and
## the same lock call. False when the gate refuses it or she cannot play that pose here.
func _start_offer(mare: Node3D, pose: String) -> bool:
	if not _press_allowed():
		return false
	var proposal := TARGET.for_pose(_mares, mare, pose)
	if proposal == null:
		return false
	if not proposal.playable():
		_toast(_stool_find_hint(proposal.blocked_need))
		return false
	if not _start(proposal.row, proposal.pose, proposal.source, proposal.bed,
			WORLD.is_private(proposal.mare)):
		return false
	_clear_hint()
	return true


func _target() -> TARGET.Proposal:
	if _lock == null or _mares == null:
		return null
	return TARGET.find(_mares)


## Build the request and ask the lock for the one live act. The idle Q value is taken first, before
## any part of the act runs, because the shield starts writing the hold on its own first frame.
func _start(row: Types.ActReady, pose: String, source: String, bed: Node3D,
		is_private: bool) -> bool:
	_take_idle_q()
	var request := Types.ActStartRequest.new()
	request.initiator = Types.Initiator.PLAYER
	request.mare = row.body
	request.mare_id = row.id
	request.pose = pose
	request.source = source
	request.bed = bed
	request.is_private = is_private
	return _lock.acquire(request) != null


func _press_allowed() -> bool:
	if _lock == null or _lock.locked():
		return false
	if not WORLD.ready() or WORLD.menu_open() or WORLD.paused():
		return false
	return WORLD.can_interact()


## Take the seated player's current Q value as the idle one. A rig with no seat has no hold to give
## back, so nothing is owed.
func _take_idle_q() -> void:
	if _q_idle_owned:
		return
	var body := WORLD.player_rig()
	if not is_instance_valid(body) or body.get("seat") == null:
		return
	_q_idle_owned = true
	_q_idle = PlayerBody.bound().q_held()


## Give the idle value back on the first free frame after the act, and only then: while the lock is
## held the shield is the only writer.
func _restore_idle_q() -> void:
	if not _q_idle_owned or (_lock != null and _lock.locked()):
		return
	_pay_idle_q()


func _pay_idle_q() -> void:
	if not _q_idle_owned:
		return
	_q_idle_owned = false
	if is_instance_valid(WORLD.player_rig()):
		PlayerBody.bound().set_q_held(_q_idle)


func _hint_text_for(proposal: TARGET.Proposal) -> String:
	if proposal == null:
		return ""
	if not proposal.playable():
		return _stool_hint(proposal.blocked_need)
	return OFFER_HINT


func _hint_key_for(proposal: TARGET.Proposal) -> String:
	if proposal == null or not proposal.playable():
		return ""
	return _key_label()


func _stool_hint(need: int) -> String:
	return NEEDS_STOOL_HINT if need <= 1 else "Needs %d footstools" % need


func _stool_find_hint(need: int) -> String:
	return "Find a footstool in a house." if need <= 1 \
		else "Find %d footstools in a house." % need


func _key_label() -> String:
	return ACT_KEYS.label(int(C.act_key))


## The HUD decides where the line is drawn; this node writes only its own idle hint. Both fields
## are compared because a blocked line drops the key cap without changing the words.
func _write_hint(text: String, key: String) -> void:
	if text == _hint_text and key == _hint_key:
		return
	_hint_text = text
	_hint_key = key
	if _hud != null:
		_hud.hint(text, key)


func _clear_hint() -> void:
	_write_hint("", "")


func _toast(text: String) -> void:
	if _hud != null and not text.is_empty():
		_hud.toast(text)
