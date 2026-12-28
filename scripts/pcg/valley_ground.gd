extends RefCounted

## Terrain tiles share their border vertices and compute normals from the
## global grid, even where a 64 m cell boundary separates two tiles.
const Plan := preload("res://scripts/pcg/valley_plan.gd")
const Field := Plan.Field
const SIZE := 32
const STEPS := int(SIZE / Field.PITCH)
const ROW := STEPS + 1
const COUNT := ROW * ROW

var _indices := PackedInt32Array()
var _lods := {}
var _material: ShaderMaterial
var _field: Field
var _previous: Array[PackedFloat32Array] = []
var _prepared := {}


func prepare(field: Field) -> void:
	for z in range(0, Field.WIDTH, SIZE):
		for x in range(0, Field.WIDTH, SIZE):
			var offset := Vector2i(x, z)
			_prepared[offset] = _samples(field, offset)


func _init() -> void:
	_lods = {0.105: _coarse_grid(2), 0.235: _coarse_grid(4)}
	_indices.resize(STEPS * STEPS * 6)
	for z in STEPS:
		for x in STEPS:
			var i := ROW * z + x
			var k := (z * STEPS + x) * 6
			_indices[k] = i
			_indices[k + 1] = i + 1
			_indices[k + 2] = i + ROW
			_indices[k + 3] = i + 1
			_indices[k + 4] = i + ROW + 1
			_indices[k + 5] = i + ROW


# Every tile retains all four full-resolution edges. A fan stitches each
# boundary block to the sparse interior, independent of its neighbour's LOD.
static func _coarse_grid(stride: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	for z in range(0, STEPS, stride):
		for x in range(0, STEPS, stride):
			var a := z * ROW + x
			var b := a + stride
			var c := b + stride * ROW
			var d := a + stride * ROW
			if x > 0 and z > 0 and x + stride < STEPS and z + stride < STEPS:
				result.append_array(PackedInt32Array([a, b, d, b, c, d]))
				continue
			var center := a + (stride >> 1) * (ROW + 1)
			_edge(result, center, a, 1, stride, z == 0)
			_edge(result, center, b, ROW, stride, x + stride == STEPS)
			_edge(result, center, c, -1, stride, z + stride == STEPS)
			_edge(result, center, d, -ROW, stride, x == 0)
	return result


static func _edge(indices: PackedInt32Array, center: int, start: int, step: int,
		stride: int, border: bool) -> void:
	var segments := stride if border else 1
	var delta := step if border else step * stride
	for i in segments:
		indices.append(center)
		indices.append(start + i * delta)
		indices.append(start + (i + 1) * delta)


func build(field: Field, cells: Dictionary, playable: bool, material: ShaderMaterial,
		scheduler: Node = null) -> Dictionary:
	_material = material
	_material.set_shader_parameter("water_clip_y", field.water_level)
	var dirty := {}
	var channels: Array[PackedFloat32Array] = [field.heights, field.track, field.wear, field.paving]
	var offsets: Array[Vector2i] = []
	for z in range(0, Field.WIDTH, SIZE):
		for x in range(0, Field.WIDTH, SIZE):
			if field == _field and _unchanged(channels, Vector2i(Vector2(x, z) / Field.PITCH)):
				continue
			offsets.append(Vector2i(x, z))
	if scheduler:
		var center := Field.ORIGIN + Vector2.ONE * (SIZE * 0.5)
		offsets.sort_custom(func(a, b): return scheduler.nearer(center + Vector2(a), center + Vector2(b)))
	var submitted := 0
	var batch_start := Time.get_ticks_usec()
	for offset in offsets:
		var key := Plan.cell_at(Field.ORIGIN + Vector2(offset))
		if scheduler and submitted == 0:
			scheduler.first_cell = key
		dirty[key] = true
		var parent: Node3D = cells[key]
		var old := parent.get_node_or_null("Ground_%s_%s" % [offset.x, offset.y])
		if old:
			old.free()
		_tile(parent, field, offset, playable)
		submitted += 1
		if scheduler and submitted < offsets.size() and scheduler.batch_due(batch_start):
			await scheduler.phase()
			batch_start = Time.get_ticks_usec()
	if not playable:
		_field = field
		_previous.clear()
		for channel in channels:
			_previous.append(channel.duplicate())
	return dirty


## The survey fills track, wear and paving in place. Snapshot each packed
## array separately so a flat tile can still detect a road-only change.
## Include a 4 m margin for normals and tree clearance.
func _unchanged(channels: Array[PackedFloat32Array], start: Vector2i) -> bool:
	const MARGIN := int(4.0 / Field.PITCH)
	var first := maxi(0, start.x - MARGIN)
	var end := mini(Field.SIDE, start.x + STEPS + 1 + MARGIN)
	for row in range(maxi(0, start.y - MARGIN), mini(Field.SIDE, start.y + STEPS + 1 + MARGIN)):
		var a := row * Field.SIDE + first
		var b := row * Field.SIDE + end
		for i in channels.size():
			if _previous[i].slice(a, b) != channels[i].slice(a, b):
				return false
	return true


static func _samples(field: Field, offset: Vector2i) -> Dictionary:
	var top := -INF
	var heights := PackedFloat32Array()
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var extra := PackedVector2Array()
	points.resize(COUNT)
	heights.resize(COUNT)
	normals.resize(COUNT)
	colors.resize(COUNT)
	extra.resize(COUNT)
	var start := Vector2i(Vector2(offset) / Field.PITCH)
	var samples := field.heights
	var traits := field.vegetation
	var track := field.track
	var wear := field.wear
	var paving := field.paving
	var water := field.beds
	for row in ROW:
		var z := row + start.y
		for col in ROW:
			var x := start.x + col
			var k := row * ROW + col
			var i := z * Field.SIDE + x
			var y := samples[i]
			top = maxf(top, y)
			heights[k] = y / Field.PITCH
			points[k] = Vector3(col * Field.PITCH - SIZE * 0.5, y, row * Field.PITCH - SIZE * 0.5)
			var dx := samples[i - 1] - samples[i + 1] if x > 0 and x < Field.SIDE - 1 else 0.0
			var dz := samples[i - Field.SIDE] - samples[i + Field.SIDE] if z > 0 and z < Field.SIDE - 1 else 0.0
			normals[k] = Vector3(dx, Field.PITCH * 2.0, dz).normalized()
			colors[k] = Color(track[i], traits[i], water[i].w, wear[i])
			extra[k] = Vector2(paving[i], 0)
	if top <= field.water_level + Field.DEEP:
		return {}
	return {"top": top, "points": points, "heights": heights, "normals": normals,
			"colors": colors, "extra": extra}


func _tile(parent: Node3D, field: Field, offset: Vector2i, playable: bool) -> void:
	var data: Dictionary = _prepared[offset] if _prepared.has(offset) else _samples(field, offset)
	_prepared.erase(offset)
	if data.is_empty():
		return
	var points: PackedVector3Array = data.points
	var tile := MeshInstance3D.new()
	tile.name = "Ground_%s_%s" % [offset.x, offset.y]
	var center := Field.ORIGIN + Vector2(offset) + Vector2.ONE * SIZE * 0.5
	tile.position = Vector3(center.x, 0, center.y) - parent.position
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = _indices
	arrays[Mesh.ARRAY_NORMAL] = data.normals
	arrays[Mesh.ARRAY_COLOR] = data.colors
	arrays[Mesh.ARRAY_TEX_UV] = data.extra
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], _lods if playable else {})
	tile.mesh = mesh
	tile.material_override = _material
	tile.layers |= preload("res://scripts/environment/island_props.gd").SHORE_MASK
	parent.add_child(tile)
	if playable:
		if data.top > field.water_level + 2.0:
			if data.get("water") != field.water_level:
				data.proxy = preload("res://scripts/pcg/world_occlusion.gd").new()
				data.proxy.terrain(points, ROW, field.water_level)
				data.water = field.water_level
			data.proxy.attach(tile, "MountainOcclusion")
		# The batch fixture retains prepared tile data across identical surveys.
		# A scene may edit the live shape, so compare against the original samples.
		var shape: HeightMapShape3D = data.get("surface")
		if not shape or shape.map_width != ROW or shape.map_depth != ROW or shape.map_data != data.heights:
			shape = HeightMapShape3D.new()
			shape.map_width = ROW
			shape.map_depth = ROW
			shape.map_data = data.heights
			data.surface = shape
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.scale = Vector3.ONE * Field.PITCH
		var body := StaticBody3D.new()
		body.collision_layer = PhysicsLayers.SOLID_WORLD
		body.name = "Terrain"
		var surfaces := preload("res://scripts/environment/terrain_surface.gd")
		body.set_meta(&"surface_sampler", surfaces.valley.bind(field, center))
		body.add_child(collision)
		tile.add_child(body)
