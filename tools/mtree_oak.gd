extends "res://scripts/environment/field_oak_study.gd"

## Review only. MTree supplies the stem, branches, UVs and shoot locations.
## Reuse the field oak's roots, leaf geometry, atlas and weather response.
func from_mtree(path: String, shape: Dictionary, seed_value: int, crown = null) -> Array[ArrayMesh]:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.has_all(["vertices", "normals", "faces", "uv", "tips", "axes"]):
		return []
	var points := _triples(data.vertices)
	var normals := _triples(data.normals)
	var tips := _triples(data.tips)
	var axes := _triples(data.axes)
	var indices := PackedInt32Array(data.faces)
	var uv := PackedFloat32Array(data.uv)
	if points.size() != normals.size() or tips.size() != axes.size() or tips.is_empty() \
			or indices.is_empty() or indices.size() % 3 != 0 or uv.size() != indices.size() * 2:
		return []
	_rng.seed = seed_value
	_height = shape.height
	_span = shape.span
	_radius = shape.radius
	_saturation = shape.get("saturation", 1.0)
	_begin(1)
	_roots(PackedVector3Array([Vector3.ZERO, Vector3.UP * 1.7]))
	var st := _surfaces[0]
	var dark := Color("70462f").srgb_to_linear()
	var ridge := Color("cf915f").srgb_to_linear()
	for i in indices.size():
		var index := indices[i]
		if index < 0 or index >= points.size():
			return []
		var p := points[index]
		var tex := Vector2(uv[2 * i], -uv[2 * i + 1])
		var pigment := dark.lerp(ridge, 0.37 + 0.14 * cos(tex.x * TAU * 9.0 + p.y))
		pigment.a = 0.57
		st.set_color(pigment)
		st.set_normal(normals[index])
		st.set_uv(tex)
		st.set_uv2(Vector2(2.0, 1.65))
		st.add_vertex(p)
	_part_ranges["bark"] = [Vector2i(_vertex_count, indices.size())]
	var wood := _weather_bark(_commit(true)[0])
	if crown != null:
		if "C" in crown.trial or "X" in crown.trial:
			crown.arms = preload("res://tools/mtree_tiers.gd").supports(points, indices)
		var leaves: ArrayMesh = crown.build(tips, axes, seed_value)
		if leaves == null:
			return []
		return [wood, leaves]
	_begin(1)
	var sprays: Array[Spray] = []
	for i in tips.size():
		var step := axes[i].normalized() * 0.105
		var shoot := PackedVector3Array([tips[i] - step * 2.0, tips[i] - step, tips[i]])
		_plan_sprays(shoot, shape.value, sprays, 0.96)
	_leaf_clusters(sprays)
	return [wood, _commit(true)[0]]


func _triples(values: Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	if values.size() % 3 == 0:
		for i in range(0, values.size(), 3):
			result.append(Vector3(values[i], values[i + 1], values[i + 2]))
	return result
