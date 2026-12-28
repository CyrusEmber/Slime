extends RefCounted

## Use the authored blades as-is. A tuft keeps one full ordered vertex stream
## for contact and fire. Only its render indices vary by projected error.
const EDGES := [0.010, 0.024]


static func build(parts: Dictionary, ranges: Dictionary, count: int) -> Dictionary:
	var lods: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	var covered := 0
	for id: String in ranges:
		var key := "blade" if id == "reed_plume" else id
		if not parts.has(key):
			return {}
		var template: Dictionary = parts[key]
		var indices: PackedInt32Array = template.indices
		var first := {}
		for i in indices.size():
			first.get_or_add(indices[i], i)
		for level in 2:
			var selected: PackedInt32Array = template.lods[level]
			var offsets := PackedInt32Array()
			for k in selected:
				if not first.has(k):
					return {}
				offsets.append(first[k])
			for span: Vector2i in ranges[id]:
				if span.y != indices.size() or span.x < 0 or span.x + span.y > count:
					return {}
				if level == 0:
					covered += span.y
				for offset in offsets:
					lods[level].append(span.x + offset)
	if covered != count or lods[0].size() >= count or lods[1].is_empty() or lods[1].size() >= lods[0].size():
		return {}
	return {EDGES[0]: lods[0], EDGES[1]: lods[1]}


static func commit(surface: SurfaceTool, parts: Dictionary, ranges: Dictionary, count: int) -> ArrayMesh:
	var lods := build(parts, ranges, count)
	if lods.is_empty():
		return surface.commit()
	var data := surface.commit_to_arrays()
	if data[Mesh.ARRAY_VERTEX].size() != count:
		return surface.commit()
	data[Mesh.ARRAY_INDEX] = PackedInt32Array(range(count))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], lods)
	mesh.set_meta(&"grass_index_count", Vector3i(count, lods[EDGES[0]].size(), lods[EDGES[1]].size()))
	mesh.set_meta(&"part_ranges", ranges)
	return mesh
