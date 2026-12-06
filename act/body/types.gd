@abstract
extends RefCounted
## Base types only; imported as `const BodyTypes := preload("types.gd")`.
## One stroke event's presentation values, reused per act so the impact fan-out allocates nothing.

class BodyImpact extends RefCounted:
	var jiggle := 0.0
	var visual := 0.0
	var tier := ""
	var strength := 0.0
	var gap := 0.0
	var quiet := false
