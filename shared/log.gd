extends RefCounted
## Service: log
## Contract: this header, frozen; edit only with the user's approval
## Scope: process
## Import: shared/log.gd
## The mod's only log sink: one prefix per line, one shared debug gate, warnings and errors always
## on. Each file logs through its own view, declared as
## `static var L := preload(...).L("<path below the mod root, without .gd>")`; the static gate keeps
## the literal equal to the file's own path.

## One file's view of the sink: its tag, the shared gate and the four calls every consumer uses.
class View extends RefCounted:
	const PREFIX := "[unfplap] "
	## The one gate, shared by every view because it lives on the class, not on an instance.
	static var _enabled := false
	var _file: String

	func _init(file: String) -> void:
		_file = file

	## Read-only: `set_debug` is the only writer, so no view can hold a level of its own.
	var enabled: bool:
		get:
			return _enabled

	func set_debug(on: bool) -> void:
		_enabled = on

	## One debug line: formatted and prefixed only while the gate is on.
	func debug(message: String, args: Array = []) -> void:
		if not _enabled:
			return
		print(_line(message if args.is_empty() else message % args))

	## A warning always reaches the log: it names a condition the player may have to act on.
	func warning(message: String, args: Array = []) -> void:
		push_warning(_line(message if args.is_empty() else message % args))

	## An error always reaches the log: the feature it names could not do its work.
	func error(message: String, args: Array = []) -> void:
		push_error(_line(message if args.is_empty() else message % args))

	## One diagnostic block: the title, then each non-empty row on its own indented line.
	func block(title: String, rows: Array) -> void:
		var text := title
		for row: Variant in rows:
			var line := str(row)
			if line.is_empty():
				continue
			text += "\n\t" + line
		debug(text)

	## The message with the mod prefix and this file's tag on every physical line it spans.
	func _line(text: String) -> String:
		var lead := PREFIX + "[" + _file + "] "
		if not text.contains("\n"):
			return lead + text
		return lead + text.replace("\n", "\n" + lead)


# gdlint: ignore=function-name
static func L(file: String) -> View:
	return View.new(file)
