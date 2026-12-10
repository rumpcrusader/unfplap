@abstract
extends RefCounted
## The typed implementation contract behind `BodySession`. `BodyActions` is the one shipped
## implementation; a suite supplies its own fake. Consumers use `BodySession` and never this file,
## and the lifecycle wrappers use the short names the actions owns.

const BodyForm := preload("../../body/form.gd")
const BodyImpact := preload("types.gd").BodyImpact
const FaceBeat := preload("../face_beat.gd")


@abstract func prepare(climax_seconds: float) -> bool
@abstract func enter() -> void
@abstract func suspend() -> bool
@abstract func resume(form: BodyForm.BodyForm) -> bool
@abstract func refresh(previous_scale: float) -> void
@abstract func release_parts() -> void
@abstract func release_end() -> void
@abstract func release_graph() -> void

@abstract func face_enter() -> void
@abstract func face_update(dt: float) -> void
@abstract func face_form(smile: float) -> void
@abstract func face_climax() -> void
@abstract func face_afterglow(close_rewarded: bool) -> void
@abstract func face_beat(moment: String, context: FaceBeat, debug: bool) -> void
@abstract func face_beat_context() -> FaceBeat
@abstract func face_upset(mood: String) -> void
@abstract func face_post_act(context: FaceBeat) -> void

@abstract func impact(event: BodyImpact) -> void
@abstract func smack() -> void
@abstract func reactions_climax() -> void
@abstract func reactions_update(dt: float) -> void
@abstract func reactions_blush_tick(dt: float) -> void
@abstract func reactions_hearts_burst() -> void

@abstract func kiss_begin(side: float) -> bool
@abstract func kiss_end() -> void
@abstract func kiss_tick(dt: float) -> void
@abstract func kiss_shown() -> bool
@abstract func kiss_set_shown(shown: bool) -> void
@abstract func kiss_active() -> bool
@abstract func kiss_amount() -> float
@abstract func kiss_set_amount(value: float) -> void
@abstract func kiss_side() -> float
@abstract func kiss_reads(live: bool, camera: Camera3D, lean_side: float, height_scale: float,
		lean_scale: float) -> void

@abstract func wings_tick(dt: float, family: String, satisfaction: float, seconds: float,
		lean_side: float) -> void
@abstract func wings_afterglow_tick(dt: float) -> void
@abstract func wings_begin_afterglow() -> void

@abstract func voice_tick(dt: float, state: String, rate: float, climax: bool) -> void
@abstract func mouth_kiss() -> void
@abstract func voice_climax() -> void

@abstract func anatomy_react() -> void

@abstract func debug_face_rows(context: FaceBeat) -> Array[String]
@abstract func debug_face_force(face: String) -> bool
@abstract func debug_face_sync_settings(debug: bool) -> void
