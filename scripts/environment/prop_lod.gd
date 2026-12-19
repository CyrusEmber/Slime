extends Node

## Static PCG batches retain their transforms, reflection layers and instance data.
## Use the largest projected placement in each region, not the region's full AABB.
const CUTS := {
	"grass": Vector2(0.215, 0.080),
	"stone": Vector2(0.325, 0.135),
	"trunk": Vector2(0.385, 0.145),
	"crown": Vector2(0.485, 0.195),
}
const MARGIN := 0.09
const SHADOW_MARGIN := 0.10
const SHADOW_SPREAD := 0.025

class Batch:
	var multi: MultiMesh
	var levels: Array[ArrayMesh]
	var cuts: Vector2
	var centers := PackedVector3Array()
	var sizes := PackedFloat32Array()
	var level := -1
	var boxes: Array[AABB] = []
	var transforms: Array[Transform3D]
	var tints: PackedColorArray
	var custom: PackedColorArray
	var active := PackedInt32Array()
	var main_view_only := false

	func set_custom(index: int, value: Color) -> void:
		custom[index] = value
		# A hidden slot can retain a second copy until the camera turns back.
		var slot := active.find(index)
		while slot >= 0:
			multi.set_instance_custom_data(slot, value)
			slot = active.find(index, slot + 1)


	func filter_visible(view: Array[Plane], sun: Vector3, floor_y: float) -> void:
		var count := 0
		for i in boxes.size():
			if main_view_only:
				if not could_contribute(boxes[i], view, Vector3.DOWN, boxes[i].end.y):
					continue
			elif not could_contribute(boxes[i], view, sun, floor_y):
				continue
			if active[count] != i:
				multi.set_instance_transform(count, transforms[i])
				if multi.use_colors:
					multi.set_instance_color(count, tints[i])
				if multi.use_custom_data:
					multi.set_instance_custom_data(count, custom[i])
				active[count] = i
			count += 1
		if multi.visible_instance_count != count:
			multi.visible_instance_count = count

	static func could_contribute(box: AABB, planes: Array[Plane], sunlight: Vector3, floor_y: float) -> bool:
		# Sweep the caster to the seabed. Each plane clips the possible travel interval.
		if sunlight.y >= -0.000001:
			return true
		var first := 0.0
		var last := maxf(0.0, (box.end.y - floor_y) / -sunlight.y)
		var center := box.get_center()
		var half_size := box.size * 0.5 + Vector3.ONE * (SHADOW_MARGIN + last * SHADOW_SPREAD)
		for plane in planes:
			var gap := plane.distance_to(center) - half_size.dot(plane.normal.abs())
			var speed := plane.normal.dot(sunlight)
			if absf(speed) < 0.000001:
				if gap > 0.0:
					return false
			elif speed > 0.0:
				last = minf(last, -gap / speed)
			else:
				first = maxf(first, -gap / speed)
			if first > last:
				return false
		return true

	func update(eye_plane: Plane, scale: float, orthogonal: bool) -> void:
		var fraction := 0.0
		var count := multi.visible_instance_count
		if count == 0:
			return
		for j in (active.size() if count < 0 else count):
			var i := active[j]
			var size := sizes[i]
			# A lateral camera move at constant view depth preserves projected size.
			var depth := 1.0 if orthogonal else maxf(0.001, eye_plane.distance_to(centers[i]) - size * 0.5)
			fraction = maxf(fraction, scale * size / depth)
			if fraction > cuts.x * (1.0 + MARGIN):
				break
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
var _last_view := []
var _sun: DirectionalLight3D


func _ready() -> void:
	process_priority = 11


func track(multi: MultiMesh, group: Dictionary, main_view_only := false) -> Batch:
	if group.lod_role == "shell":
		return null
	var batch := Batch.new()
	batch.main_view_only = main_view_only
	batch.multi = multi
	batch.levels = group.levels
	if batch.levels.size() == 1:
		batch.level = 0
	batch.cuts = CUTS[group.lod_role]
	batch.transforms = group.transforms
	batch.tints = group.tints
	batch.custom = group.custom_data
	batch.active = PackedInt32Array(range(multi.instance_count))
	var bounds := multi.mesh.get_aabb()
	var world: Transform3D = get_parent().global_transform if is_inside_tree() else Transform3D.IDENTITY
	for placement: Transform3D in group.transforms:
		var full := world * placement
		batch.boxes.append(full * bounds)
		batch.centers.append(full * bounds.get_center())
		var size := bounds.size * full.basis.get_scale().abs()
		batch.sizes.append(size[size.max_axis_index()])
	batches.append(batch)
	return batch


func move_instance(batch: Batch, index: int, pose: Transform3D) -> void:
	batch.transforms[index] = pose
	var full: Transform3D = get_parent().global_transform * pose
	batch.boxes[index] = full * batch.levels[0].get_aabb()
	batch.centers[index] = batch.boxes[index].get_center()
	var slot := batch.active.find(index)
	while slot >= 0:
		batch.multi.set_instance_transform(slot, pose)
		slot = batch.active.find(index, slot + 1)
	_last_view.clear()


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if not is_instance_valid(_sun):
		var lights := get_parent().find_children("*", "DirectionalLight3D", true, false)
		if lights.size() == 1:
			_sun = lights[0]
	var sun := -_sun.global_basis.z if is_instance_valid(_sun) else Vector3.ZERO
	var projection := camera.get_camera_projection()
	var pose := camera.get_camera_transform()
	var state := [pose, projection, sun]
	if state == _last_view:
		return
	_last_view = state
	var view := camera.get_frustum()
	var floor_y := float(get_parent().RINGS.back()[1]) - SHADOW_MARGIN
	var eye_plane := Plane(-pose.basis.z, pose.origin)
	var orthogonal := camera.projection == Camera3D.PROJECTION_ORTHOGONAL
	for batch in batches:
		batch.filter_visible(view, sun, floor_y)
		if batch.levels.size() > 1:
			batch.update(eye_plane, projection.y.y * 0.5, orthogonal)
