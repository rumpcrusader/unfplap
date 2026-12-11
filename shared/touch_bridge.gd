extends RefCounted
## One host callable for the VR touch bridge; the typed wrapper keeps the callback strong.
## The affection view fires it, so the event name stays with that read.

var run := Callable()
