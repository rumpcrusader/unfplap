extends "res://world/characters/openpony/pony_mouth.gd"
## Shared mouth fake: the expression and viseme recorder the face, anatomy and world suites drive.

var writes: Array[String] = []
var visemes: Array[String] = []
var clears := 0

func set_expression(name: String, amount: float, _blend := -1.0) -> void:
	writes.append("%s=%.2f" % [name, amount])

func set_viseme(letter: String, _blend := -1.0) -> void:
	visemes.append(letter)

func clear(_blend := -1.0) -> void:
	clears += 1
