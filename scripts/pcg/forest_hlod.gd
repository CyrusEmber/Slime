extends Node3D

## A cell owns its draw batches, but each tree chooses its own detail.
const Batch := preload("res://scripts/environment/mesh_batch.gd")
const Volume := preload("res://scripts/pcg/crown_volume.gd")
const Cards := preload("res://scripts/render/crown_impostors.gd")
const CUTS := [180.0, 85.0, 42.0, 18.0]
const MARGIN := 0.09
# Motion bounds use metres. Pad both the cell extent and matrix roundoff.
const DEPTH_EPSILON := 0.002
const RADIUS_PADDING_FACTOR := 1.0001
const RELATIVE_ROUNDOFF := 0.00005
const RIGID_ERROR_SQUARED := 1e-10

const DENSE := 48
const DENSE_QUADRANT := 20
const HALF_CELL := preload("res://scripts/pcg/valley_plan.gd").CELL * 0.5
const QUARTER_CELL := HALF_CELL * 0.5

# Same double-precision boundaries as the original strict transition tests.
static var _lower := PackedFloat64Array()
static var _upper := PackedFloat64Array()
static var _near_factor := PackedFloat64Array()
static var _far_factor := PackedFloat64Array()
static var _shared := CameraSample.new()

var _bark: ShaderMaterial
var _foliage: ShaderMaterial
var _cards: Cards
var _local: Node3D
var _poses: Array[Transform3D] = []
var _centers := PackedVector3Array()
var _heights := PackedFloat32Array()
var _levels := PackedInt32Array()
var _parts: Array[Array] = []
var _zones := PackedInt32Array()
var _near_zones := PackedInt32Array()
var _town := false
var _capacity := [0, 0, 0, 0]
var _batches := {}
var _spares := [[], []]
var _owners := {}
var _slots := [PackedInt32Array(), PackedInt32Array()]
var _dirty := {}
var _keys: Array[Array] = []
var _last_view := Transform3D.IDENTITY
var _last_scale := -1.0
var _orthogonal := false
var _edge_cosine := 0.0

# Static crown centers. The anchor always belongs to the last full scan.
var _center := Vector3.ZERO
var _radius := -1.0
var _anchor_center := Vector3.ZERO
var _anchor_camera := Vector3.ZERO
var _anchor_forward := Vector3.ZERO
var _anchor_vertical := 0.0
var _anchor_edge := 0.0
var _radial_lead := 0.0
var _slack := 0.0


class CameraSample:
	var frame := -1
	var camera_id := 0
	var pose := Transform3D.IDENTITY
	var projection := Projection()
	var viewport_height := 0.0
	var inverse := Transform3D.IDENTITY
	var scale := 0.0
	var edge := 0.0
	var ortho := false

	func sample(camera: Camera3D, height: float) -> void:
		# Controllers can straddle a camera move, FOV edit or resize in one frame.
		var current_frame := Engine.get_process_frames()
		var current_pose := camera.get_camera_transform()
		var current_projection := camera.get_camera_projection()
		if frame == current_frame and camera_id == camera.get_instance_id() \
				and pose == current_pose and projection == current_projection and viewport_height == height:
			return
		frame = current_frame
		camera_id = camera.get_instance_id()
		pose = current_pose
		projection = current_projection
		viewport_height = height
		inverse = pose.affine_inverse()
		scale = height * projection.y.y * 0.5
		edge = 1.0 / sqrt(1.0 + 1.0 / (projection.x.x * projection.x.x)
				+ 1.0 / (projection.y.y * projection.y.y))
		ortho = camera.projection == Camera3D.PROJECTION_ORTHOGONAL


static func _static_init() -> void:
	_upper.append(INF)
	for cut: float in CUTS:
		_lower.append(cut * (1.0 - MARGIN))
		_upper.append(cut * (1.0 + MARGIN))
	_lower.append(-INF)
	for level in CUTS.size() + 1:
		_near_factor.append(1.0 / _upper[level])
		_far_factor.append(INF if level == CUTS.size() else 1.0 / _lower[level])


## Keep the generator's trunk bodies and the preview path. One controller
## groups all trees of a settlement layer, including its distant proxies.
static func attach_town(host: Node3D, samples: Array[Dictionary], library: RefCounted,
		playable: bool, layers := 0) -> bool:
	if not Batch.attach_trees(host, samples, library, playable, layers):
		return false
	if playable and not samples.is_empty() and RenderingServer.get_rendering_device():
		var controller := new()
		controller.name = "TownForestHLOD"
		controller.setup(host.get_node("Trees"), samples, library, true)
		host.add_child(controller)
	return true


func setup(local: Node3D, samples: Array[Dictionary], library: RefCounted, town := false) -> void:
	_local = local
	_town = town
	_partition(samples)
	var recipes := Batch.tree_recipes(library)
	var variants := {}
	for sample in samples:
		var parts := recipes.get_parts(sample.asset, sample.seed)
		var crown: ArrayMesh = parts.back().mesh
		var pose: Transform3D = sample.transform
		var bounds: AABB = crown.get_meta(&"placement_bounds", crown.get_aabb())
		_poses.append(pose)
		_centers.append(pose * bounds.get_center())
		_heights.append(bounds.size.y * pose.basis.y.length())
		_levels.append(-1)
		if not variants.has(crown):
			var broad: bool = sample.asset == "oak" and not crown.has_meta(&"woodland_sprays")
			var distant := recipes.get_parts(sample.asset, sample.seed if broad else 0)
			var mid: ArrayMesh = parts.front().levels.back().get_meta(&"forest_trunks")[0]
			var trunk: ArrayMesh = distant.front().levels.back().get_meta(&"forest_trunks")[1]
			var source: ArrayMesh = distant.back().levels.back()
			source = source.get_meta(&"volume_source", source)
			var meshes := []
			for level in 2:
				meshes.append([parts.front().levels[level], parts.back().levels[level]])
			meshes.append([mid, parts.back().levels[2]])
			for small in [false, true]:
				meshes.append([trunk, Volume.build(source, sample.asset in ["pine", "shore_pine"], small)])
			variants[crown] = meshes
		_parts.append(variants[crown])
	for slots: PackedInt32Array in _slots:
		slots.resize(_poses.size())
	_bark = library.get_material("beach_bark")
	_foliage = library.get_material("beach_frond")
	if not _foliage.has_meta(Cards.KEY) and Cards.enabled():
		Cards.prepare(recipes, _foliage)
	if _foliage.has_meta(Cards.KEY):
		_cards = _foliage.get_meta(Cards.KEY)
	# Keep the immutable LOD0 MultiMeshes and trunk bodies, but defer their
	# shader slots until a whole grove actually switches to local rendering.
	if RenderingServer.get_rendering_device():
		_local.hide()
		for child in _local.get_children():
			if child is MultiMeshInstance3D and child.material_override:
				var batch := child as MultiMeshInstance3D
				var material := batch.material_override
				batch.material_override = null
				batch.visibility_changed.connect(batch.set_material_override.bind(material), CONNECT_ONE_SHOT)
	hide()


func _partition(samples: Array[Dictionary]) -> void:
	var cells := {}
	for sample in samples:
		var p: Vector3 = sample.transform.origin
		var zone := 0
		if _town:
			var cell := Vector2i(floori(p.x / QUARTER_CELL), floori(p.z / QUARTER_CELL))
			zone = cells.get_or_add(cell, cells.size())
			if zone == _capacity.size():
				_capacity.append(0)
		elif samples.size() >= DENSE:
			zone = int(p.x >= HALF_CELL) + 2 * int(p.z >= HALF_CELL)
		_zones.append(zone)
		_capacity[zone] += 1
	if _town or samples.size() < DENSE or _capacity.max() < DENSE_QUADRANT:
		return
	# 0..3 are quadrants. 4..19 are their children, only used for LOD0/1.
	for i in 16:
		_capacity.append(0)
	_near_zones = _zones.duplicate()
	for i in samples.size():
		if _capacity[_zones[i]] >= DENSE_QUADRANT:
			var p: Vector3 = samples[i].transform.origin
			var x := clampi(floori(p.x / QUARTER_CELL), 0, 3)
			var z := clampi(floori(p.z / QUARTER_CELL), 0, 3)
			_near_zones[i] = 4 + x + z * 4
			_capacity[_near_zones[i]] += 1


static func level_for(pixels: float, previous: int) -> int:
	var level := previous
	while pixels < _lower[level]:
		level += 1
	while pixels > _upper[level]:
		level -= 1
	return level


func _ready() -> void:
	add_to_group(&"entry_lod")
	if _cards and not _cards.tracked:
		_cards.track(preload("res://scripts/activity/runtime.gd").find(self))


func _process(_delta: float) -> void:
	update_detail()


func update_detail() -> void:
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d()
	if not camera:
		return
	_shared.sample(camera, viewport.get_visible_rect().size.y)
	var view := _shared.inverse * global_transform
	var scale := _shared.scale
	var edge := _shared.edge
	var ortho := _shared.ortho
	if view == _last_view and scale == _last_scale and ortho == _orthogonal and edge == _edge_cosine:
		return
	_last_view = view
	_last_scale = scale
	_orthogonal = ortho
	_edge_cosine = edge
	select_detail(view, scale, ortho, edge)


# Cheap distant crowns and their shared trunks stay together across quadrants.
func _key(tree: int, level: int, part: int) -> Array:
	# Mesh choices and partitions are fixed at setup. Retain only visited
	# keys, independent of the lifetime of the recycled MultiMeshes.
	if _keys.is_empty():
		_keys.resize(_centers.size())
	var keys := _keys[tree]
	var index := level * 2 + part
	if keys.is_empty():
		keys.resize((CUTS.size() + 1) * 2)
	elif keys[index] != null:
		return keys[index]
	var zone := _zones[tree] if level < 3 or _town else -1
	if level < 2 and not _near_zones.is_empty():
		zone = _near_zones[tree]
	var key := [_parts[tree][level][part], zone]
	keys[index] = key
	return key


func _bound_centers() -> void:
	var bounds := AABB(_centers[0], Vector3.ZERO)
	for p in _centers:
		bounds = bounds.expand(p)
	_center = bounds.get_center()
	_radius = bounds.size.length() * 0.5


func select_detail(view: Transform3D, scale: float, ortho := false, edge := 0.0) -> void:
	if _centers.is_empty():
		return
	if _radius < 0.0:
		_bound_centers()
	var vertical := view.basis.y.length() * scale
	var transposed := view.basis.transposed()
	var gram := transposed * view.basis
	var error := maxf((gram.x - Vector3.RIGHT).length_squared(),
			maxf((gram.y - Vector3.UP).length_squared(), (gram.z - Vector3.BACK).length_squared()))
	# Radial distance is rotation invariant only for rigid transforms.
	var guard := not ortho and vertical > 0.0 and edge > 0.0 and edge <= 1.0 and error <= RIGID_ERROR_SQUARED
	if guard:
		var here := view * _center
		var camera := view.affine_inverse().origin
		if _slack > 0.0 and edge == _anchor_edge:
			var dz := absf(here.z - _anchor_center.z) + _radius * transposed.z.distance_to(_anchor_forward)
			var dr := camera.distance_to(_anchor_camera) * edge
			var reach := here.length() + _radius * RADIUS_PADDING_FACTOR + 1.0
			var roundoff := (reach + _anchor_center.length() + _radius) * RELATIVE_ROUNDOFF + DEPTH_EPSILON
			# Forward depth must close the minimum radial lead before it can dominate.
			var drift := maxf(dr, dz - _radial_lead) + roundoff
			if drift + absf(_anchor_vertical / vertical - 1.0) * reach < _slack:
				return
		_anchor_center = here
		_anchor_camera = camera
		_anchor_forward = transposed.z
		_anchor_vertical = vertical
		_anchor_edge = edge

	var changed := false
	var limit := INF
	var gap := INF
	for i in _centers.size():
		var point := view * _centers[i]
		var radial := point.length() * edge
		var depth := 1.0 if ortho else maxf(maxf(radial, -point.z), 0.01)
		var height := _heights[i] * vertical
		var previous := _levels[i]
		# Reuse depth for both the strict pixel test and the next motion bound.
		# A positive interior margin certifies the old level without any division.
		if guard:
			gap = minf(gap, radial + point.z)
			if previous >= 0:
				var margin := minf(depth - height * _near_factor[previous],
						height * _far_factor[previous] - depth)
				if margin > DEPTH_EPSILON:
					limit = minf(limit, margin)
					continue
		var level := level_for(height / depth, maxi(0, previous))
		if guard:
			limit = minf(limit, minf(depth - height * _near_factor[level],
					height * _far_factor[level] - depth))
		if level == previous:
			continue
		changed = true
		_levels[i] = level
		for part in 2:
			var key := _key(i, level, part)
			if previous >= 0:
				var old := _key(i, previous, part)
				if key == old:
					continue
				_remove(old, i, part)
			var owners: Array = _owners.get_or_add(key, [])
			_slots[part][i] = owners.size()
			var node: MultiMeshInstance3D = _batches.get(key)
			if node:
				node.multimesh.set_instance_transform(owners.size(), _poses[i])
			owners.append(i)
			_dirty[key] = part
	_slack = maxf(0.0, limit - DEPTH_EPSILON) if guard else 0.0
	_radial_lead = maxf(0.0, gap) if guard else 0.0
	if not changed:
		return
	_local.visible = not _town and _near_zones.is_empty() and _levels.count(0) == _levels.size()
	visible = not _local.visible
	# Finish all slot moves before recycling. An empty key can fill again
	# during the same scan, and a change of region can replace most keys.
	for key in _dirty:
		if not _owners[key].is_empty():
			continue
		var node: MultiMeshInstance3D = _batches[key]
		_spares[_dirty[key]].append(node)
		_batches.erase(key)
		_owners.erase(key)
	for key in _dirty:
		if not _owners.has(key):
			continue
		var active: Array = _owners[key]
		var node: MultiMeshInstance3D = _batches.get(key)
		if not node:
			var first: int = active[0]
			var level := _levels[first]
			var part: int = _dirty[key]
			node = _acquire(key, part, level)
			for slot in active.size():
				node.multimesh.set_instance_transform(slot, _poses[active[slot]])
		node.multimesh.visible_instance_count = active.size()
		# Unused capacity and old tail transforms must not enlarge this batch.
		# The billboard quad changes with the view. Bound it by the crown.
		var local: AABB = key[0].get_aabb()
		var bounds: AABB = _poses[active[0]] * local
		for slot in range(1, active.size()):
			bounds = bounds.merge(_poses[active[slot]] * local)
		node.multimesh.custom_aabb = bounds
	# One spare per role covers small changes without retaining every past LOD.
	for pool: Array in _spares:
		while pool.size() > 1:
			pool.pop_back().free()
		if not pool.is_empty() and pool[0].visible:
			pool[0].hide()
			pool[0].multimesh.visible_instance_count = 0
	_dirty.clear()


# Swap the last active tree into the vacated slot. Other placements keep
# their indices, including the trunk shared by both distant crown levels.
func _remove(key: Array, tree: int, part: int) -> void:
	var owners: Array = _owners[key]
	var slot: int = _slots[part][tree]
	var last: int = owners.pop_back()
	if last != tree:
		owners[slot] = last
		_slots[part][last] = slot
		_batches[key].multimesh.set_instance_transform(slot, _poses[last])
	_dirty[key] = part


func _acquire(key: Array, part: int, level: int) -> MultiMeshInstance3D:
	var batch: MultiMeshInstance3D = _spares[part].pop_back()
	if not batch:
		var empty: Array[Transform3D] = []
		batch = Batch.build(key[0], _foliage if part == 1 else _bark, empty)
		batch.layers = _local.get_child(0).layers
		batch.extra_cull_margin = _local.get_child(0).extra_cull_margin
		add_child(batch)
	else:
		if part == 0 or not _cards:
			batch.multimesh.mesh = key[0]
		batch.show()
	if part == 1:
		if _cards:
			_cards.apply(batch, key[0], _foliage, level >= 3)
		batch.set_instance_shader_parameter(&"distant_crown", level >= 3)
	var capacity: int = _poses.size() if key[1] == -1 else _capacity[key[1]]
	if batch.multimesh.instance_count < capacity:
		batch.multimesh.instance_count = capacity
	_batches[key] = batch
	return batch
