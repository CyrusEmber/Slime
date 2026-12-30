extends RefCounted

## Continue the valley south beyond its fine drainage grid. Keep the join
## on grid vertices so both physics surfaces share the same bank profile.
const Field := preload("res://scripts/pcg/valley_field.gd")
const Highland := preload("highland.gd")
const START := Field.WIDTH
const PITCH := 8
const WIDTH := 257
const DEPTH := 353
const LEFT := -1216
const NECK := -192
const END := START + PITCH * (DEPTH - 1)
const BOUNDS := Rect2(LEFT, START, PITCH * (WIDTH - 1), END - START)

var center: Vector3
var _sea: float
var _samples := PackedFloat32Array()
var _tiles: Array[Highland] = []
var _cuts: Array[Rect2i] = []


func generate(rng: RandomNumberGenerator, field: Field) -> void:
	_sea = field.water_level
	var config := preload("res://data/world/mainland.tres")
	var jitter := config.center_x_jitter_m
	var elevation := config.elevation_range_m
	var z_range := config.center_z_range_m
	center = Vector3(NECK + rng.randi_range(-jitter, jitter), _sea + rng.randf_range(elevation.x, elevation.y),
			rng.randi_range(z_range.x, z_range.y))
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = config.relief_frequency
	noise.fractal_octaves = config.relief_octaves
	_samples.resize(WIDTH * DEPTH)
	for row in DEPTH:
		var z := START + row * PITCH
		var spread := smoothstep(START, START + 1050, z)
		var axis := lerpf(NECK, center.x, spread)
		for col in WIDTH:
			var x := LEFT + col * PITCH
			var at := Vector2(x, z)
			var ridge := noise.get_noise_2dv(at)
			var coast := minf(46 + spread * (730 + 80 * ridge) - absf(x - axis), END - z - 96)
			var distance := at.distance_to(Vector2(center.x, center.z))
			var inland := lerpf(2.0, center.y - _sea + ridge * config.relief_m, spread)
			var ground := lerpf(Field.DEEP, inland, smoothstep(-38, 32, coast))
			_samples[row * WIDTH + col] = _sea + lerpf(center.y - _sea - 0.12, ground,
					smoothstep(625, 760, distance))
	field.join_inland(self)


func generate_highlands(field: Field, terrain_seed: int) -> void:
	_tiles.clear()
	_cuts.clear()
	field.alpine = null
	field.volcanic = {}
	var config := preload("res://data/world/mainland.tres")
	# Follow the same seeded axis as the coast, before the capital apron.
	var z := START + 87 * PITCH
	var axis := lerpf(NECK, center.x, smoothstep(START, START + 1050, z))
	for side: int in [-1, 1]:
		var rise := config.snow_rise_m if side < 0 else config.volcanic_rise_m
		var at := Vector2i(roundi(axis / PITCH) * PITCH + side * 31 * PITCH, z)
		if rise <= 0 or Vector2(at).distance_to(Vector2(center.x, center.z)) < 760 + Highland.HALF:
			continue
		var tile := Highland.new()
		tile.build(at, terrain_seed, _sea, _coarse_height, rise, side < 0)
		_tiles.append(tile)
		_cuts.append(Rect2i((tile.bounds.position - Vector2i(LEFT, START)) / PITCH, tile.bounds.size / PITCH))
		if side < 0:
			field.alpine = tile
		else:
			field.volcanic = tile.volcanic


func height(at: Vector2) -> float:
	for tile in _tiles:
		if tile.bounds.has_point(Vector2i(at.floor())):
			return tile.height(at)
	return _coarse_height(at)


func _coarse_height(at: Vector2) -> float:
	var p := (at - Vector2(LEFT, START)) / PITCH
	if p.x < 0 or p.y < 0 or p.x >= WIDTH - 1 or p.y >= DEPTH - 1:
		return _sea + Field.DEEP
	var i := int(p.y) * WIDTH + int(p.x)
	var f := p - p.floor()
	if f.x + f.y <= 1:
		return _samples[i] + f.x * (_samples[i + 1] - _samples[i]) + f.y * (_samples[i + WIDTH] - _samples[i])
	var corner := _samples[i + WIDTH + 1]
	return corner + (1 - f.x) * (_samples[i + WIDTH] - corner) + (1 - f.y) * (_samples[i + 1] - corner)


func _build_mesh() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_color(Color(0, 0, 0, 0))
	for row in DEPTH:
		for col in WIDTH:
			var i := row * WIDTH + col
			mesh.add_vertex(Vector3(LEFT + col * PITCH, _samples[i], START + row * PITCH))
			if row < DEPTH - 1 and col < WIDTH - 1 and not _cut(col, row):
				for index: int in [i, i + 1, i + WIDTH, i + 1, i + WIDTH + 1, i + WIDTH]:
					mesh.add_index(index)
	mesh.generate_normals()
	return mesh.commit()


func _cut(col: int, row: int) -> bool:
	for rect in _cuts:
		if rect.has_point(Vector2i(col, row)):
			return true
	return false


func attach(host: Node3D, library: RefCounted, playable: bool) -> void:
	var cache: Dictionary = library.get_meta(&"hinterland_cache", {})
	var reuse: bool = cache.get("samples") == _samples and cache.get("cuts", []) == _cuts
	var land := MeshInstance3D.new()
	land.name = "Hinterland"
	land.mesh = cache.mesh.duplicate() if reuse else _build_mesh()
	if library.has_meta(&"hinterland_cache"):
		cache.hit = reuse
		if not reuse:
			cache.erase("surface")
			cache.samples = _samples.duplicate()
			cache.cuts = _cuts.duplicate()
			cache.mesh = land.mesh.duplicate()
	land.material_override = library.get_material("valley_ground")
	land.layers |= preload("res://scripts/environment/island_props.gd").SHORE_MASK
	host.add_child(land)
	if playable:
		var body := StaticBody3D.new()
		body.collision_layer = PhysicsLayers.SOLID_WORLD
		var collider := CollisionShape3D.new()
		var surface: HeightMapShape3D = cache.get("surface") if reuse else null
		if not surface or surface.map_width != WIDTH or surface.map_depth != DEPTH \
				or surface.map_data.to_byte_array() != cache.metres.to_byte_array():
			surface = HeightMapShape3D.new()
			surface.map_width = WIDTH
			surface.map_depth = DEPTH
			var metres := _samples.duplicate()
			for i in metres.size():
				metres[i] /= PITCH
			# Jolt treats NaN samples as holes. Keep the shared boundary intact.
			for rect in _cuts:
				for row in range(rect.position.y + 1, rect.end.y):
					for col in range(rect.position.x + 1, rect.end.x):
						metres[row * WIDTH + col] = NAN
			surface.map_data = metres
			cache.metres = metres
			cache.surface = surface
		collider.shape = surface
		collider.scale = Vector3.ONE * PITCH
		body.position = Vector3(NECK, 0, (START + END) * 0.5)
		body.add_child(collider)
		land.add_child(body)
	for tile in _tiles:
		tile.attach(land, playable)
