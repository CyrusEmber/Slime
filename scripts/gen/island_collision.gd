extends RefCounted
## One slot per original triangle. Only the partition is cached, never vertices.
const Cache := preload("res://scripts/gen/world_cache.gd")
const REVISION := 2
const LAKE_CELL := 1.0
const SHORE_CELL := 12.0
const DEEP_CELL := 48.0

var hit := false
var chunks: Array[PackedVector3Array] = []


static func cell(at: Vector2, pitch := SHORE_CELL) -> Vector2i:
	return Vector2i(floori(at.x / pitch + 0.5), floori(at.y / pitch + 0.5))


func prepare(faces: PackedVector3Array, lake: Vector2, folder: String) -> void:
	var cache := Cache.new(folder, "island-solids", [REVISION, lake, LAKE_CELL, SHORE_CELL, DEEP_CELL],
			faces.to_byte_array() if not folder.is_empty() else PackedByteArray())
	@warning_ignore("integer_division")
	var count := faces.size() / 3
	var slots := cache.read(count * 4).to_int32_array()
	hit = not slots.is_empty() and _group(faces, slots)
	if hit:
		return
	var cells := {}
	slots.resize(count)
	for i in count:
		var j := i * 3
		var center := (faces[j] + faces[j + 1] + faces[j + 2]) / 3.0
		var at := Vector2(center.x, center.z) - lake
		# Fine cells separate the lake bed from its banks. Large offshore
		# triangles stay whole even if they straddle several cell boundaries.
		var pitch := SHORE_CELL
		if center.y < -2.0:
			pitch = DEEP_CELL
		elif absf(at.x) < SHORE_CELL * 0.5 and absf(at.y) < SHORE_CELL * 0.5:
			pitch = LAKE_CELL
		# Replace the entire central shore cell. No coarse bucket may wrap
		# around the lake and span its open water.
		var tile := cell(at, pitch)
		var key := Vector3i(tile.x, int(pitch), tile.y)
		if not cells.has(key):
			cells[key] = cells.size()
		slots[i] = cells[key]
	_group(faces, slots)
	if not folder.is_empty():
		cache.store(slots.to_byte_array())


func _group(faces: PackedVector3Array, slots: PackedInt32Array) -> bool:
	# Appending through a nested packed array copies its growing buffer.
	# Gather indices first and allocate each face buffer only once.
	var groups: Array[Array] = []
	for i in slots.size():
		var slot := slots[i]
		if slot < 0 or slot > groups.size():
			return false
		if slot == groups.size():
			groups.append([])
		groups[slot].append(i * 3)
	chunks.clear()
	for group in groups:
		var chunk := PackedVector3Array()
		chunk.resize(group.size() * 3)
		var offset := 0
		for j: int in group:
			chunk[offset] = faces[j]
			chunk[offset + 1] = faces[j + 1]
			chunk[offset + 2] = faces[j + 2]
			offset += 3
		chunks.append(chunk)
	return true


func mount(land: MeshInstance3D, sampler: Callable, scheduler: Node = null) -> void:
	var shapes: Array[ConcavePolygonShape3D] = []
	var start := Time.get_ticks_usec()
	for chunk in chunks:
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(chunk)
		shapes.append(shape)
		if scheduler and scheduler.batch_due(start):
			await scheduler.phase(&"island_collision")
			start = Time.get_ticks_usec()
	var body := StaticBody3D.new()
	body.name = "SandPoint_col"
	body.collision_layer = PhysicsLayers.SOLID_WORLD
	body.set_meta(&"surface_sampler", sampler)
	# Register all parts before the body enters the physics space.
	var owner_id := body.create_shape_owner(body)
	for shape in shapes:
		body.shape_owner_add_shape(owner_id, shape)
	land.add_child(body)
	land.move_child(body, 0)
