extends RefCounted
## The game's own Controls capture, reduced to the one button the act key needs. It owns the key
## events only while `capturing`; Escape cancels and puts the old label back.

class KeyCaptureButton extends Button:
	signal captured(code: int)

	var capturing := false
	var normal_text := ""

	func _init() -> void:
		theme_type_variation = "Key"
		focus_mode = Control.FOCUS_ALL
		clip_text = true
		alignment = HORIZONTAL_ALIGNMENT_CENTER

	func set_key_text(value: String) -> void:
		normal_text = value
		text = value

	func start_capture() -> void:
		capturing = true
		text = "Press a key…"

	func _input(event: InputEvent) -> void:
		if not capturing or disabled or not is_visible_in_tree():
			return
		if not event is InputEventKey:
			return
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		var code := key.physical_keycode if key.physical_keycode != 0 else key.keycode
		if code == KEY_ESCAPE:
			capturing = false
			text = normal_text
			get_viewport().set_input_as_handled()
			return
		capturing = false
		captured.emit(code)
		get_viewport().set_input_as_handled()
