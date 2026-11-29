extends "res://mods/unfplap/tests/support/suite.gd"
## The summary score: a skipped or stopped act, an early end, a clean great act and a bad one.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_summary.gd

const SUMMARY := preload("res://mods/unfplap/act/summary.gd")
const TYPES := preload("res://mods/unfplap/shared/types.gd")
const ACT_METER := preload("res://mods/unfplap/shared/act_meter.gd")
const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const PONY := "test_mare"


func run() -> void:
	_check_skips()
	_check_stop()
	_check_early()
	_check_great()
	_check_bad()
	if failures == 0:
		print("SUMMARY_PASS")
	finish()


## An aborted or too-short act grades as skipped, so history writes nothing.
func _check_skips() -> void:
	var aborted := _metrics()
	aborted.ending = TYPES.FinishReason.ABORTED
	check(_grade(aborted).skipped, "an aborted act grades as skipped")
	var short := _metrics()
	short.seconds = 0.0
	short.meter.thrusts = 0
	var short_summary := _grade(short)
	check(short_summary.skipped, "a too-short act grades as skipped")
	check_contains(short_summary.reasons, "short_act", "the skip names the short act")


## A stop is always a severe bad act, whatever the surrounding counters were.
func _check_stop() -> void:
	var metrics := _metrics()
	metrics.ending = TYPES.FinishReason.STOPPED
	metrics.meter.pony_climaxes = 2
	metrics.meter.touch_dislikes = {"ear": 1}
	metrics.meter.talk_dislikes = 1
	var out := _grade(metrics)
	check(not out.skipped, "a stop is a graded act")
	check_eq(out.grade, "bad", "a stop grades bad")
	check(out.severe, "a stop is always severe")
	check_eq(out.romance, -1, "a stop loses romance")
	check(not out.positive, "a stop is never positive")
	check_contains(out.reasons, "stopped_by_her", "the reasons name the stop")
	check_contains(out.reasons, "disliked_ear", "the reasons keep the disliked touch")
	# The lasting mood is the base game's; the summary only names it, by her own tolerance.
	var preferences := _preferences()
	var expected := "angry" if str(preferences.get("tolerance", "normal")) == "strict" else "annoyed"
	check_eq(out.mood, expected, "a stop leaves her angry or annoyed by her tolerance")


## An early end with nothing else wrong is a plain bad act: she is sad, not annoyed.
func _check_early() -> void:
	var metrics := _metrics()
	metrics.ending = TYPES.FinishReason.EARLY
	metrics.meter.thrusts = 40
	var out := _grade(metrics)
	check_eq(out.grade, "bad", "an unfinished act grades bad")
	check(not out.severe, "an unfinished act with no dislike is not severe")
	check_eq(out.mood, "sad", "an early end leaves her sad")
	check_eq(out.romance, -1, "an early end grades bad and loses romance")


## A clean act with two climaxes is a great act: positive, rewarded and happy.
func _check_great() -> void:
	var metrics := _metrics()
	var meter := metrics.meter
	meter.thrusts = 60
	meter.pony_climaxes = 2
	meter.intensity_total = 4
	meter.intensity_right = 4
	meter.pattern_total = 4
	meter.pattern_right = 4
	var preferences := _preferences()
	if not (preferences.get("talk", []) as Array).is_empty():
		meter.talk_liked = 3
		meter.player_lines = 2
	var out := _grade(metrics)
	check(not out.skipped, "a full act is graded")
	check_eq(out.grade, "great", "a clean act with two climaxes is great")
	check(out.positive, "a great act is positive")
	check(out.reward, "a great act rewards")
	check_eq(out.romance, 2, "a great act raises romance")
	check_eq(out.mood, "happy", "a great act leaves her happy")
	check(out.total > 0, "the grade counts the checks it applied")
	check(out.right > 0, "the grade counts the checks that passed")


## Dislikes and an early end score a bad act with its own reasons.
func _check_bad() -> void:
	var metrics := _metrics()
	var meter := metrics.meter
	meter.thrusts = 40
	meter.pony_climaxes = 0
	meter.touch_dislikes = {"ear": 3}
	metrics.ending = TYPES.FinishReason.EARLY
	var out := _grade(metrics)
	check_eq(out.grade, "bad", "a disliked early act grades bad")
	check(out.severe, "three dislikes are severe")
	check_eq(out.mood, "annoyed", "a severe bad act reads annoyed")
	check_contains(out.reasons, "ended_early", "the reasons name the early end")
	check_contains(out.reasons, "too_many_dislikes", "the reasons name the dislike total")
	check_approx(out.quality, 0.0, "a bad act has no quality", 0.001)


func _grade(metrics: TYPES.ActMetrics) -> TYPES.ActSummary:
	var preferences := _preferences()
	var summary := SUMMARY.new()
	return summary.grade(metrics, preferences, PREFERENCES.seeks_talk(preferences),
		PREFERENCES.seeks_touch(preferences))


func _preferences() -> Dictionary:
	return PREFERENCES.resolve(C.char(PONY).preferences)


func _metrics() -> TYPES.ActMetrics:
	var metrics := TYPES.ActMetrics.new()
	metrics.pony_id = PONY
	metrics.event_id = "act_summary"
	metrics.seconds = 400.0
	metrics.ending = TYPES.FinishReason.COMPLETED
	metrics.meter = ACT_METER.new()
	metrics.meter.thrusts = 60
	return metrics
