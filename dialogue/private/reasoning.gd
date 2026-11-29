extends RefCounted
## The reasoning words and parsers: her proactive offer, Anon's offer and the two replies. The prompt
## text stays in the shipped document; the transport is the facade's.

const PROMPTS_DATA := preload("res://mods/unfplap/shared/prompts_data.gd")
const PROMPT_TEXT := preload("res://mods/unfplap/shared/prompt_text.gd")

const MODE_MARE_OFFER := "mare_offer"
const MODE_ANON_OFFER := "anon_offer"
const MODE_ANON_DECISION := "anon_decision"
const MODE_MARE_RESPONSE := "mare_response"

const MAX_REPLY_CHARS := 256

const POSE_MISSIONARY := "missionary"
const POSE_STANDING := "standing"


static func valid_mode(mode: String) -> bool:
	return mode in [MODE_MARE_OFFER, MODE_ANON_OFFER, MODE_ANON_DECISION, MODE_MARE_RESPONSE]


## The instruction for one request kind, or "" for an unknown kind.
static func instruction(mode: String) -> String:
	if not valid_mode(mode):
		return ""
	var rows: Dictionary = PROMPTS_DATA.prompts_block("classify")
	return PROMPT_TEXT.render(rows.get(mode, ""), {})


## The JSON payload for one request. The caller supplies the context and the option rows; this
## module only names the keys the shipped instruction expects.
static func payload(mode: String, request: Dictionary) -> Dictionary:
	match mode:
		MODE_MARE_OFFER:
			return {
				"context": request.get("context", {}),
				"options": _rows(request.get("options", [])),
			}
		MODE_ANON_OFFER:
			return {
				"player_line": str(request.get("text", "")).strip_edges(),
				"options": _rows(request.get("options", [])),
				"context": request.get("context", {}),
			}
		MODE_ANON_DECISION:
			return {
				"offer": str(request.get("offer", "")).strip_edges(),
				"player_reply": str(request.get("text", "")).strip_edges(),
			}
		MODE_MARE_RESPONSE:
			return {
				"player_offer": str(request.get("text", "")).strip_edges(),
				"option": request.get("option", {}),
				"context": request.get("context", {}),
			}
	return {}


## Parse one reply through the request kind's parser. The result is plain data; the facade turns
## it into its typed `Reply`. An unknown kind is a failure.
static func parse(mode: String, reply: String, error: String, option_count: int) -> Dictionary:
	match mode:
		MODE_MARE_OFFER:
			return _parse_offer(reply, error, option_count, true)
		MODE_ANON_OFFER:
			return _parse_offer(reply, error, option_count, false)
		MODE_ANON_DECISION:
			return _parse_decision(reply, error)
		MODE_MARE_RESPONSE:
			return _parse_response(reply, error)
	return {"failed": true}


## The ask line for a proposal, built from the initiator's facts. It reads the pose, the cuddle and
## privacy flags, the relationship, history and heat notes; the purpose comes from the shipped ask
## text.
static func ask_line(facts: Dictionary) -> String:
	var pose := str(facts.get("pose", ""))
	var cuddle := bool(facts.get("cuddle", false))
	var private := bool(facts.get("private", false))
	var opening := "purpose_default"
	if cuddle:
		opening = "purpose_cuddle"
	elif pose == POSE_MISSIONARY:
		opening = "purpose_bed"
	elif pose == POSE_STANDING:
		opening = "purpose_standing"
	var mode := "purpose_free"
	if not private:
		mode = "purpose_public"
	elif pose == POSE_STANDING:
		mode = "purpose_free_standing"
	elif pose == POSE_MISSIONARY:
		mode = "purpose_free_bed"
	var openings: Dictionary = PROMPTS_DATA.prompts_block("ask.openings")
	var modes: Dictionary = PROMPTS_DATA.prompts_block("ask.modes")
	return PROMPT_TEXT.render(PROMPTS_DATA.prompts_block("ask.purpose"), {
		"opening": PROMPT_TEXT.render(str(openings.get(opening, "")), {}),
		"relation": str(facts.get("relation", "")),
		"mode": PROMPT_TEXT.render(str(modes.get(mode, "")), {}),
		"heat": PROMPT_TEXT.render(PROMPTS_DATA.prompts_block("ask.heat"), {})
			if bool(facts.get("heat", false)) else "",
		"history": str(facts.get("history", "")),
	})


static func _parse_offer(reply: String, error: String, option_count: int,
		in_range_required: bool) -> Dictionary:
	var out := {"offers": false, "option_index": -1, "failed": false, "out_of_range": false}
	var parsed := _parse(reply, error)
	if parsed.is_empty():
		out["failed"] = true
		return out
	if not parsed.get("offer") is bool:
		out["failed"] = true
		return out
	if not bool(parsed.get("offer", false)):
		return out
	if not _is_int(parsed.get("option")):
		out["failed"] = true
		return out
	var index := int(parsed.get("option"))
	out["option_index"] = index
	out["out_of_range"] = index < 0 or index >= option_count
	if bool(out["out_of_range"]):
		if in_range_required:
			out["option_index"] = -1
		return out
	out["offers"] = true
	return out


## A malformed reply is a failure; a clear "unclear" is a refusal, not a failure.
static func _parse_decision(reply: String, error: String) -> Dictionary:
	var out := {"answer": "refuse", "failed": false}
	var parsed := _parse(reply, error)
	if parsed.is_empty():
		out["failed"] = true
		return out
	var answer := _answer_text(parsed.get("answer", ""))
	if answer.is_empty():
		out["failed"] = true
		return out
	if answer != "unclear":
		out["answer"] = answer
	return out


## A reasoning failure is `refuse` with `failed`, so the caller ends the route without a decided no.
static func _parse_response(reply: String, error: String) -> Dictionary:
	var out := {"answer": "refuse", "failed": false}
	var parsed := _parse(reply, error)
	if parsed.is_empty():
		out["failed"] = true
		return out
	var answer := _answer_text(parsed.get("answer", ""))
	if answer.is_empty() or answer == "unclear":
		out["failed"] = true
		return out
	out["answer"] = answer
	return out


static func _rows(options: Variant) -> Array:
	if not options is Array:
		return []
	var out: Array = []
	for row: Variant in (options as Array):
		if row is Dictionary:
			out.append(row)
	return out


static func _answer_text(value: Variant) -> String:
	var text := str(value).strip_edges().to_lower()
	if text in ["accept", "accepted", "yes"]:
		return "accept"
	if text in ["refuse", "refused", "decline", "declined", "no"]:
		return "refuse"
	if text in ["counter_offer", "counter", "not_here", "not here"]:
		return "counter_offer"
	if text in ["unclear", "ambiguous"]:
		return "unclear"
	return ""


static func _parse(reply: String, error: String) -> Dictionary:
	if not error.is_empty():
		return {}
	var text := reply.strip_edges()
	if text.is_empty() or text.length() > MAX_REPLY_CHARS:
		return {}
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return {}
	var parsed: Variant = parser.data
	return parsed if parsed is Dictionary else {}


static func _is_int(value: Variant) -> bool:
	return value is int or value is float
