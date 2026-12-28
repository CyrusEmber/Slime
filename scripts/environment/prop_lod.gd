extends Node

## Static PCG batches retain their transforms, reflection layers and instance data.
## Godot culls each spatial MultiMesh independently in camera and shadow passes.
const CUTS := {
	"grass": Vector2(0.215, 0.080),
	"stone": Vector2(0.325, 0.135),
	"trunk": Vector2(0.385, 0.145),
	"crown": Vector2(0.485, 0.195),
}
const MARGIN := 0.09


class Batch:
	var node: MultiMeshInstance3D
	var multi: MultiMesh
	var levels: Array[ArrayMesh]
	var cuts: Vector2
	var center_bounds: AABB
	var largest := 0.0
	var level := -1
	var transforms: Array[Transform3D]
	var tints: PackedColorArray
	var custom: PackedColorArray
	var role: StringName
	var _original: Dictionary

	## Query original placements, independent of masked MultiMesh slot order.
	func describe(index: int) -> Dictionary:
		if not is_instance_valid(node) or index < 0 or index >= transforms.size():
			return {}
		var pose := transforms[index]
		if node.is_inside_tree():
			pose = node.global_transform * pose
		var original: Vector3 = _original.get(index, transforms[index].origin)
		return preload("res://scripts/world/world_object.gd").describe({
			"asset": role, "transform": pose, "key": [role, original]})

	func set_custom(index: int, value: Color) -> void:
		custom[index] = value
		multi.set_instance_custom_data(index, value)

	# PCG edits change the placement set. Gameplay never remaps a plant's slot.
	func apply_mask(masked: Callable) -> void:
		var keep := PackedInt32Array()
		for i in transforms.size():
			var pos := transforms[i].origin
			if not masked.call(Vector2(pos.x, pos.z)):
				keep.append(i)
		if keep.size() == transforms.size() and multi.instance_count == keep.size():
			return
		multi.instance_count = keep.size()
		for slot in keep.size():
			var index := keep[slot]
			multi.set_instance_transform(slot, transforms[index])
			if multi.use_colors:
				multi.set_instance_color(slot, tints[index])
			if multi.use_custom_data:
				multi.set_instance_custom_data(slot, custom[index])

	func update(eye_plane: Plane, scale: float, orthogonal: bool) -> void:
		# Upper bound on projected size, including off-camera casters.
		var depth := 1.0
		if not orthogonal:
			var nearest := center_bounds.get_support(-eye_plane.normal)
			depth = maxf(0.001, eye_plane.distance_to(nearest) - largest * 0.5)
		var fraction := scale * largest / depth
		var next := select(fraction)
		if next != level:
			level = next
			multi.mesh = levels[level]

	func select(fraction: float) -> int:
		if level < 0:
			return int(fraction < cuts.x) + int(fraction < cuts.y)
		var next := level
		while next < 2 and fraction < cuts[next] * (1.0 - MARGIN):
			next += 1
		while next > 0 and fraction > cuts[next - 1] * (1.0 + MARGIN):
			next -= 1
		return next


var batches: Array[Batch] = []
var cache_hit := false
var _detail: Array[Batch] = []
var _last_view := []
# The kingdom inspection camera can restrict the view to the gate opening.
var inspection_planes: Array[Plane] = []:
	set(planes):
		if planes == inspection_planes:
			return
		inspection_planes = planes
		for batch in batches:
			var node := batch.node
			node.visible = true
			if planes.is_empty():
				continue
			var bounds := node.global_transform * node.get_aabb().grow(node.extra_cull_margin)
			for plane in planes:
				if plane.is_point_over(bounds.get_support(-plane.normal)):
					node.visible = false
					break


func _ready() -> void:
	add_to_group(&"entry_lod")
	process_priority = 11


func reset_preview(first_overlay: int, masked: Callable) -> void:
	# Keep the authored batches intact so removing an exclusion restores the same instances.
	batches.resize(first_overlay)
	_detail.clear()
	for batch in batches:
		batch.apply_mask(masked)
		if batch.levels.size() > 1:
			_detail.append(batch)
	_last_view.clear()


func track(node: MultiMeshInstance3D, group: Dictionary) -> Batch:
	var batch := Batch.new()
	batch.node = node
	batch.role = group.get("lod_role", "")
	batch.multi = node.multimesh
	batch.levels = group.levels
	batch.transforms = group.transforms
	batch.tints = group.tints
	batch.custom = group.custom_data
	batches.append(batch)
	if batch.levels.size() == 1:
		batch.level = 0
		return batch
	batch.cuts = CUTS.trunk if group.lod_role == "deadwood" else CUTS[group.lod_role]
	var bounds := batch.multi.mesh.get_aabb()
	var world := node.global_transform if node.is_inside_tree() else Transform3D.IDENTITY
	for placement in batch.transforms:
		var full := world * placement
		var center := full * bounds.get_center()
		if batch.largest == 0.0:
			batch.center_bounds = AABB(center, Vector3.ZERO)
		else:
			batch.center_bounds = batch.center_bounds.expand(center)
		var size := bounds.size * full.basis.get_scale().abs()
		batch.largest = maxf(batch.largest, size[size.max_axis_index()])
	_detail.append(batch)
	_last_view.clear()
	return batch


func move_instance(batch: Batch, index: int, pose: Transform3D) -> void:
	# Interactive palms always use the original mesh. MultiMesh updates its bounds.
	batch._original.get_or_add(index, batch.transforms[index].origin)
	batch.transforms[index] = pose
	batch.multi.set_instance_transform(index, pose)


func _process(_delta: float) -> void:
	update_detail()


func update_detail() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var projection := camera.get_camera_projection()
	var pose := camera.get_camera_transform()
	var state := [pose, projection]
	if state == _last_view:
		return
	_last_view = state
	var eye_plane := Plane(-pose.basis.z, pose.origin)
	var orthogonal := camera.projection == Camera3D.PROJECTION_ORTHOGONAL
	for batch in _detail:
		batch.update(eye_plane, projection.y.y * 0.5, orthogonal)
