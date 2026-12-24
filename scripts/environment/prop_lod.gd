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

# A plane clips every instance along the same ray. Keep its rate in
# double precision so a grazing caster crosses the same LOD boundary.
class ShadowSweep:
	var planes: Array[Plane]
	var sunlight: Vector3
	var axes := PackedVector3Array()
	var speeds := PackedFloat64Array()

	func _init(view: Array[Plane], light: Vector3) -> void:
		planes = view
		sunlight = light
		for plane in planes:
			var axis := plane.normal.abs()
			axes.append(axis)
			speeds.append(plane.normal.dot(light) - SHADOW_SPREAD * axis.dot(Vector3.ONE))

	func first_entry(box: AABB, floor_y: float) -> float:
		# Sweep the caster to the seabed. Each plane clips the possible travel interval.
		if sunlight.y >= -0.000001:
			return 0.0
		var first := 0.0
		var last := maxf(0.0, (box.end.y - floor_y) / -sunlight.y)
		var center := box.get_center()
		var half_size := box.size * 0.5 + Vector3.ONE * SHADOW_MARGIN
		for i in planes.size():
			var plane := planes[i]
			var axis := axes[i]
			var gap := plane.distance_to(center) - half_size.dot(axis)
			# The penumbra grows along the ray. Its full seabed width only applies at the end.
			var speed := speeds[i]
			if absf(speed) < 0.000001:
				if gap > 0.0:
					return INF
			elif speed > 0.0:
				last = minf(last, -gap / speed)
			else:
				first = maxf(first, -gap / speed)
			if first > last:
				return INF
		return first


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
	var shadow_entry := PackedFloat32Array()
	var shadow_direction := Vector3.ZERO
	var main_view_only := false
	var inspection_mask := PackedByteArray()

	func set_custom(index: int, value: Color) -> void:
		custom[index] = value
		# A hidden slot can retain a second copy until the camera turns back.
		var slot := active.find(index)
		while slot >= 0:
			multi.set_instance_custom_data(slot, value)
			slot = active.find(index, slot + 1)

	func filter_visible(view: Array[Plane], sun: Vector3, floor_y: float) -> void:
		filter_sweep(ShadowSweep.new(view, Vector3.DOWN if main_view_only else sun), floor_y)

	func filter_sweep(sweep: ShadowSweep, floor_y: float) -> void:
		var count := 0
		shadow_direction = sweep.sunlight
		for i in boxes.size():
			if not inspection_mask.is_empty() and inspection_mask[i]:
				continue
			var floor_height := boxes[i].end.y if main_view_only else floor_y
			var entry := sweep.first_entry(boxes[i], floor_height)
			if entry == INF:
				continue
			shadow_entry[i] = entry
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
		return first_contribution(box, planes, sunlight, floor_y) != INF

	static func first_contribution(box: AABB, planes: Array[Plane], sunlight: Vector3, floor_y: float) -> float:
		return ShadowSweep.new(planes, sunlight).first_entry(box, floor_y)

	func update(eye_plane: Plane, scale: float, orthogonal: bool) -> void:
		var fraction := 0.0
		var count := multi.visible_instance_count
		if count == 0:
			return
		var depth_gain := maxf(0.0, eye_plane.normal.dot(shadow_direction))
		for j in (active.size() if count < 0 else count):
			var i := active[j]
			var size := sizes[i]
			# A caster behind the camera may only cast a distant shadow into the view.
			var near_depth := eye_plane.distance_to(centers[i]) - size * 0.5
			var depth := 1.0 if orthogonal else maxf(0.001, near_depth + shadow_entry[i] * depth_gain)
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
# Inspection can limit island props to an opening. Gameplay uses the camera frustum alone.
var inspection_planes: Array[Plane] = []
var _last_view := []
var _sun: DirectionalLight3D


func _ready() -> void:
	process_priority = 11


func reset_preview(first_overlay: int, masked: Callable) -> void:
	# Keep the authored batches intact so removing an exclusion restores the same instances.
	batches.resize(first_overlay)
	for batch in batches:
		batch.inspection_mask.resize(batch.transforms.size())
		for i in batch.transforms.size():
			var pos := batch.transforms[i].origin
			batch.inspection_mask[i] = int(masked.call(Vector2(pos.x, pos.z)))
	_last_view.clear()


func track(multi: MultiMesh, group: Dictionary, main_view_only := false) -> Batch:
	var batch := Batch.new()
	batch.main_view_only = main_view_only
	batch.multi = multi
	batch.levels = group.levels
	if batch.levels.size() == 1:
		batch.level = 0
	else:
		batch.cuts = CUTS.trunk if group.lod_role == "deadwood" else CUTS[group.lod_role]
	batch.transforms = group.transforms
	batch.tints = group.tints
	batch.custom = group.custom_data
	batch.active = PackedInt32Array(range(multi.instance_count))
	batch.shadow_entry.resize(multi.instance_count)
	var bounds := multi.mesh.get_aabb()
	var bend_margin := 0.24 if group.lod_role in ["grass", "trunk", "crown"] else 0.0
	var world: Transform3D = get_parent().global_transform if is_inside_tree() else Transform3D.IDENTITY
	for placement: Transform3D in group.transforms:
		var full := world * placement
		batch.boxes.append((full * bounds).grow(bend_margin))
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
		# The armour fill lights a separate layer and casts no shadows.
		var lights := get_parent().find_children("*", "DirectionalLight3D", true, false).filter(
				func(light: DirectionalLight3D) -> bool: return light.shadow_enabled)
		if lights.size() == 1:
			_sun = lights[0]
	var sun := -_sun.global_basis.z if is_instance_valid(_sun) else Vector3.ZERO
	var projection := camera.get_camera_projection()
	var pose := camera.get_camera_transform()
	var state := [pose, projection, sun, inspection_planes]
	if state == _last_view:
		return
	_last_view = state
	var view := camera.get_frustum()
	view.append_array(inspection_planes)
	var floor_y := float(get_parent().RINGS.back()[1]) - SHADOW_MARGIN
	var eye_plane := Plane(-pose.basis.z, pose.origin)
	var orthogonal := camera.projection == Camera3D.PROJECTION_ORTHOGONAL
	var sunlight := ShadowSweep.new(view, sun)
	var main_view := ShadowSweep.new(view, Vector3.DOWN)
	for batch in batches:
		batch.filter_sweep(main_view if batch.main_view_only else sunlight, floor_y)
		if batch.levels.size() > 1:
			batch.update(eye_plane, projection.y.y * 0.5, orthogonal)
