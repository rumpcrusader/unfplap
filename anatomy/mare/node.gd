extends Node
## ANATOMY -- node, attached to the mare. The optional mare anatomy; it never replaces the body or
## the rig. The core owns the shared body reads, garment and tail state; this node owns one mare's
## presentation and act handles.

const Core := preload("../core.gd")
const Heat := preload("../../heat/node.gd")
const Body := preload("../../body/body.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

## The name the roster parents it under and the Act finds it by.
const NODE_NAME := "UnfplapAnatomy"

var _pony: Node3D
var _heat: Heat
var _core: Core
var _act: Core.ActPresentation
var _handle: Body = null


func _init(pony: Node3D, heat: Heat, core: Core) -> void:
	_pony = pony
	_heat = heat
	_core = core


func _ready() -> void:
	_handle = Body.of(_pony)
	if _handle == null:
		present()
		return
	_handle.form_revised.connect(_on_form_revised)
	_handle.transformed.connect(_on_transformed)
	if _handle.presented_is(_pony):
		present(_handle)


func _on_form_revised() -> void:
	if _handle == null or not _handle.presented_is(_pony):
		return
	present(_handle)


func _on_transformed() -> void:
	if _handle == null or not _handle.presented_is(_pony):
		return
	present(_handle)


func _process(_dt: float) -> void:
	PERF.begin("mare_anatomy_process")
	if is_instance_valid(_core) and is_instance_valid(_pony):
		_core.rest(_pony, _heat.rest_open() if is_instance_valid(_heat) else 0.0)
		var beats := _heat.take_wink() if is_instance_valid(_heat) else 0
		if beats > 0:
			_core.wink(_pony, beats)
	PERF.end("mare_anatomy_process")


## The Act's handles, bound at Start and released at Finish. The returned presentation is the handle
## the Act drives; `exit_act` is its one end.
func enter_act(mode: String) -> Core.ActPresentation:
	if not is_instance_valid(_core):
		return null
	var view := Core.PoseView.new()
	view.family = "standing" if mode == "standing" else "bed"
	view.frame = mode
	_act = _core.begin_act(_pony, view)
	return _act


func exit_act() -> void:
	if _act != null:
		_act.end()
		_act = null


## The presentation the roster calls when the body or its form changed.
func present(handle: Variant = null) -> void:
	if is_instance_valid(_core):
		_core.present(_pony, handle)


func withdraw() -> void:
	if is_instance_valid(_core):
		_core.withdraw(_pony)


## The node's life is the membership: when the roster frees it, the core releases her controller,
## tail row and form.
func _exit_tree() -> void:
	withdraw()


## The world-space opening the footstool reach is measured from; INF when the anatomy is absent.
## The standing offer and the act's stool part read the same point.
func entrance_point() -> Vector3:
	return _core.entrance_point(_pony) if is_instance_valid(_core) else Vector3.INF
