extends "res://mods/unfplap/tests/support/suite.gd"
## The one log sink: the per-file tag, the prefix on every physical line and the shared gate.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/log/test_log.gd

static var L := preload("res://mods/unfplap/shared/log.gd").L("tests/log/test_log")
## A second view, so the suite can prove that the gate is one value for every file. The second
## preload of the sink is deliberate: this file is the one place two views exist at once.
static var OTHER := preload("res://mods/unfplap/shared/log.gd").L("tests/log/other")  # gdlint: ignore=duplicated-load


func run() -> void:
	_check_format()
	_check_multiline()
	_check_shared_gate()
	if failures == 0:
		print("LOG_PASS")
	finish()


## One message carries the mod prefix and the file's own tag, and nothing else.
func _check_format() -> void:
	check_eq(L._line("hello"), "[unfplap] [tests/log/test_log] hello",
		"one line carries the mod prefix and its tag")
	check(L._line("hello").count("[unfplap]") == 1, "a single line carries one prefix")


## Every physical line of a multi-line message carries the full prefix and tag.
func _check_multiline() -> void:
	var text := L._line("first\nsecond")
	check_eq(text,
		"[unfplap] [tests/log/test_log] first\n[unfplap] [tests/log/test_log] second",
		"both physical lines carry the tag")
	check(text.count("[unfplap]") == 2, "a two-line message carries two prefixes")


## The gate is one value on the view class: either view's switch moves both.
func _check_shared_gate() -> void:
	L.set_debug(false)
	check(not L.enabled, "the switch closes the file's own view")
	check(not OTHER.enabled, "the switch closes every other view")
	L.set_debug(true)
	check(L.enabled, "the switch opens the file's own view")
	check(OTHER.enabled, "the switch opens every other view")
	OTHER.set_debug(false)
	check(not L.enabled and not OTHER.enabled, "a second view writes the same gate")
	L.set_debug(false)
	check(not L.enabled, "the gate is left closed for the next suite")
