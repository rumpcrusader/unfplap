extends RefCounted
## The one skin-tone policy the anatomy shell and the tail dock share: one 0…1 slider between the
## coat's own fill/shade, a darker pair and a dark pair. Keeping it pure and shared is what stops
## the two visible surfaces from drifting apart when the slider moves.

## The pair a tone resolves to, `[fill, shade]`. Both inputs are the coat's own colours; the tone
## is the slider value, unclamped like the surface it colours.
static func of(fill: Color, shade: Color, tone: float) -> Array[Color]:
	var darker_fill := fill.darkened(0.1)
	var darker_shade := shade.darkened(0.16)
	if tone <= 0.5:
		var k := tone / 0.5
		var low: Array[Color] = [fill.lerp(darker_fill, k), shade.lerp(darker_shade, k)]
		return low
	var k := (tone - 0.5) / 0.5
	var high: Array[Color] = [
		darker_fill.lerp(Color(0.26, 0.22, 0.26), k),
		darker_shade.lerp(Color(0.17, 0.14, 0.18), k),
	]
	return high
