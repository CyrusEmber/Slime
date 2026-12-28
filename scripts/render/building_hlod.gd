extends MeshInstance3D

## A single native visibility parent chooses the cluster OR its original lots
## per viewport. Keep all openings, occluders, contacts and actor batches separate.
const GROUP := &"building_clusters"
const DISTANCE := 68.0
const MARGIN := 4.0
const CELL := 24.0
var detail: Array[MeshInstance3D] = []
var triangles := 0
var payload := 0
var build_usec := 0
var bind_usec := 0


## Input arrays belong to an immutable district recipe. Never change its LODs.
static func prepare(models: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if models.size() < 3 or not ClassDB.class_exists(&"SlimeProxyMesh"):
		return result
	var builder: RefCounted = ClassDB.instantiate(&"SlimeProxyMesh")
	var groups := {}
	for model in models:
		var p: Vector3 = model.pose.origin
		var cell := Vector2i((Vector2(p.x, p.z) / CELL).round())
		groups.get_or_add(cell, []).append(model)
	for lots: Array in groups.values():
		if lots.size() < 3:
			continue
		var start := Time.get_ticks_usec()
		var pieces := {}
		var sources := {}
		for lot in lots:
			sources["House_" + lot.id] = lot.groups.keys()
			for family: String in lot.groups:
				var batch: RefCounted = lot.groups[family]
				var data: Array = batch.arrays()
				if not batch.distant.is_empty():
					data[Mesh.ARRAY_INDEX] = batch.distant
				elif not batch.far.is_empty():
					data[Mesh.ARRAY_INDEX] = batch.far
				pieces.get_or_add(family, []).append([lot.pose, data])
		var merged := {}
		for family: String in pieces:
			var surface: Array = builder.merge(pieces[family])
			if surface.is_empty():
				break
			merged[family] = surface
		if merged.size() == pieces.size():
			result.append({"lots": sources, "surfaces": merged, "usec": Time.get_ticks_usec() - start})
	return result


static func attach(host: Node3D, records: Array[Dictionary]) -> void:
	for record in records:
		var proxy := new()
		if not proxy._link(host, record):
			proxy.free()


func _link(host: Node3D, record: Dictionary) -> bool:
	var start := Time.get_ticks_usec()
	var finishes := {}
	for path: String in record.lots:
		var house := host.get_node_or_null(path) as MeshInstance3D
		var keys: Array = record.lots[path]
		if not house or not house.mesh or not house.visible or not house.visibility_parent.is_empty() \
				or house.mesh.get_surface_count() != keys.size():
			return false
		if detail.is_empty():
			layers = house.layers
			cast_shadow = house.cast_shadow
		if house.layers != layers or house.cast_shadow != cast_shadow:
			return false
		for i in keys.size():
			var mat := house.get_active_material(i)
			if not mat or finishes.get_or_add(keys[i], mat) != mat:
				return false
		detail.append(house)
	if finishes.is_empty() or record.surfaces.size() != finishes.size():
		return false
	var proxy := ArrayMesh.new()
	for family: String in finishes:
		if not record.surfaces.has(family):
			return false
		var data: Array = record.surfaces[family]
		var count: int = data[Mesh.ARRAY_VERTEX].size()
		var indices: int = data[Mesh.ARRAY_INDEX].size()
		triangles += indices / 3
		# Packed vertex, normal+tangent, UV and RGBA8 plus the native index width.
		payload += count * 32 + indices * (2 if count <= 65536 else 4)
		proxy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		proxy.surface_set_material(proxy.get_surface_count() - 1, finishes[family])
	mesh = proxy
	name = "Cluster_" + String(detail[0].name)
	visibility_range_begin = DISTANCE + mesh.get_aabb().size.length() * 0.5
	visibility_range_begin_margin = MARGIN
	host.add_child(self)
	add_to_group(GROUP)
	enable(true)
	build_usec = record.usec
	bind_usec = Time.get_ticks_usec() - start
	return true


func enable(active: bool) -> void:
	active = active and mesh != null
	for house in detail:
		if not is_instance_valid(house) or not house.visible:
			active = false
			break
	for house in detail:
		if is_instance_valid(house):
			house.visibility_parent = house.get_path_to(self) if active else NodePath()
	visible = active


func retire() -> void:
	enable(false)
	mesh = null
