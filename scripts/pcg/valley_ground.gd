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
var _material: ShaderMaterial
var _field: Field
var _previous: Array[PackedFloat32Array] = []


func _init() -> void:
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


func build(field: Field, cells: Dictionary, playable: bool, material: ShaderMaterial) -> Dictionary:
	_material = material
	_material.set_shader_parameter("water_clip_y", field.water_level)
	var dirty := {}
	var channels: Array[PackedFloat32Array] = [field.heights, field.track, field.wear, field.paving]
	for z in range(0, Field.WIDTH, SIZE):
		for x in range(0, Field.WIDTH, SIZE):
			var corner := Field.ORIGIN + Vector2(x, z)
			var key := Plan.cell_at(corner)
			if field == _field and _unchanged(channels, Vector2i(Vector2(x, z) / Field.PITCH)):
				continue
			dirty[key] = true
			var parent: Node3D = cells[key]
			var old := parent.get_node_or_null("Ground_%s_%s" % [x, z])
			if old:
				old.free()
			_tile(parent, field, Vector2i(x, z), playable)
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


func _tile(parent: Node3D, field: Field, offset: Vector2i, playable: bool) -> void:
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
		return
	var tile := MeshInstance3D.new()
	tile.name = "Ground_%s_%s" % [offset.x, offset.y]
	var center := Field.ORIGIN + Vector2(offset) + Vector2.ONE * SIZE * 0.5
	tile.position = Vector3(center.x, 0, center.y) - parent.position
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = _indices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = extra
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	tile.mesh = mesh
	tile.material_override = _material
	tile.layers |= preload("res://scripts/environment/island_props.gd").SHORE_MASK
	parent.add_child(tile)
	if playable:
		var shape := HeightMapShape3D.new()
		shape.map_width = ROW
		shape.map_depth = ROW
		shape.map_data = heights
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.scale = Vector3.ONE * Field.PITCH
		var body := StaticBody3D.new()
		body.name = "Terrain"
		var surfaces := preload("res://scripts/environment/terrain_surface.gd")
		body.set_meta(&"surface_sampler", surfaces.valley.bind(field, center))
		body.add_child(collision)
		tile.add_child(body)
