extends Node3D

## Visual-only harvest prop. One selection controls base and all detachable items.
const Model = preload("res://scripts/environment/harvest_model.gd")
const DATA := "res://assets/models/harvest/%s.res"
const HIGH := "res://assets/models/demo_high/%s.res"
const SURFACE := preload("res://assets/shaders/environment/harvest.gdshader")
# Fractions of viewport height, with separate approach and retreat boundaries.
const BOUNDARIES := [0.28, 0.115, 0.042]
const MARGIN := 0.09

var level := -1
var items: Array[MeshInstance3D] = []
var base: MeshInstance3D
var _model: Model
var _height := 0.0
var batch: Batch
var _slot := -1


# Garden plots share one camera read. Preview plants and old engines retain
# per-node updates. Membership changes only on entry and exit, never in the
# projection loop. Detachable fruit stays owned by each plant.
class Batch:
	var query: RefCounted
	var members: Array[Node3D] = []
	var heights := PackedFloat64Array()
	var counts := PackedByteArray()
	var levels := PackedByteArray()
	var _down := PackedFloat64Array()
	var _up := PackedFloat64Array()
	var _host: Node3D

	func _init(host: Node3D) -> void:
		_host = host
		var backend := preload("res://scripts/activity/physics_batch.gd").native
		if backend and backend.has_method(&"screen_changes") and OS.get_environment("SLIME_HARVEST_BATCH") != "0":
			query = backend
		for boundary in BOUNDARIES:
			_down.append(boundary * (1.0 - MARGIN))
			_up.append(boundary * (1.0 + MARGIN))

	func join(plant: Node3D) -> bool:
		if not query or not is_instance_valid(_host) or not _host.is_ancestor_of(plant) \
				or not plant._model or plant._model.bases.size() <= 1:
			return false
		plant._slot = members.size()
		members.append(plant)
		heights.append(plant._height)
		counts.append(plant._model.bases.size())
		levels.append(plant.level)
		if members.size() == 1:
			_host.set_process(true)
		return true

	func leave(slot: int) -> void:
		var last := members.size() - 1
		if slot != last:
			members[slot] = members[last]
			members[slot]._slot = slot
			heights[slot] = heights[last]
			counts[slot] = counts[last]
			levels[slot] = levels[last]
		members.pop_back()
		heights.resize(last)
		counts.resize(last)
		levels.resize(last)
		if last == 0:
			_host.set_process(false)

	func update(camera: Camera3D) -> void:
		if not camera or members.is_empty():
			return
		var changes: PackedInt32Array = query.screen_changes(camera, members, heights, counts, levels, _down, _up)
		for i in range(0, changes.size(), 2):
			members[changes[i]].select_level(changes[i + 1])


func _enter_tree() -> void:
	if batch and not batch.join(self):
		batch = null
		set_process(_model != null and _model.bases.size() > 1)


func _exit_tree() -> void:
	if _slot >= 0:
		batch.leave(_slot)
		_slot = -1


func _ready() -> void:
	# Garden plots bind their mesh before entering the tree, previews bind it afterwards.
	set_process(_slot < 0 and _model != null and _model.bases.size() > 1)


func setup(id: String) -> bool:
	if level >= 0 or not id.is_valid_ascii_identifier() or not ResourceLoader.exists(DATA % id):
		return false
	return setup_model(load(DATA % id) as Model)


func setup_model(model: Model) -> bool:
	if level >= 0 or model == null:
		return false
	_model = model
	base = MeshInstance3D.new()
	add_child(base)
	for anchor in _model.anchors:
		var item := MeshInstance3D.new()
		item.transform = anchor
		add_child(item)
		items.append(item)
	select_level(0)
	if is_node_ready():
		set_process(model.bases.size() > 1)
	var bounds := base.mesh.get_aabb()
	for item in items:
		bounds = bounds.merge(item.transform * item.mesh.get_aabb())
	_height = bounds.size.y
	return true


func select_level(index: int) -> void:
	if index == level:
		return
	base.mesh = _model.bases[index]
	for item in items:
		item.mesh = _model.items[index]
	level = index
	if _slot >= 0:
		batch.levels[_slot] = index


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and level >= 0 and is_visible_in_tree():
		_update_for_camera(camera)


func _update_for_camera(camera: Camera3D) -> void:
	# Project a camera-facing ruler so a top-down view still gets a nonzero size.
	var center := to_global(Vector3.UP * (_height * 0.5))
	if camera.is_position_behind(center):
		return
	var span := camera.global_basis.y.normalized() * global_basis.y.length() * _height
	var pixels := camera.unproject_position(center).distance_to(camera.unproject_position(center + span))
	var fraction := pixels / camera.get_viewport().get_visible_rect().size.y
	var next := level
	while next + 1 < _model.bases.size() and fraction < BOUNDARIES[next] * (1.0 - MARGIN):
		next += 1
	while next > 0 and fraction > BOUNDARIES[next - 1] * (1.0 + MARGIN):
		next -= 1
	select_level(next)
