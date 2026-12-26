extends RefCounted

## Convert the recipe's branch tips into a shared pool of canopy cards.
## Keep the source bounds for PCG placement and the original far silhouettes.
const Tiers = preload("res://scripts/environment/canopy_tiers.gd")
const UVS := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
const COUNTS := {"oak": 1668, "pine": 960, "cypress": 540}
const PIGMENT := {"oak": Color(0.57, 0.67, 0.31), "pine": Color("637b43"), "cypress": Color("597238")}

var _rng := RandomNumberGenerator.new()
var _surfaces: Array[SurfaceTool] = []
var _bounds: AABB
var _species: String
var _index := 0


func build(source: ArrayMesh, species: String, seed_value: int) -> Array[ArrayMesh]:
	_species = species
	_bounds = source.get_aabb()
	_rng.seed = seed_value
	for level in 3:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
		_surfaces.append(st)
	var points: PackedVector3Array = source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var tips := PackedVector3Array()
	var ranges: Dictionary = source.get_meta(&"part_ranges")
	for span: Vector2i in ranges.blade:
		var box := AABB(points[span.x], Vector3.ZERO)
		for i in range(span.x + 1, span.x + span.y):
			box = box.expand(points[i])
		tips.append(box.get_center())
	if species == "oak":
		if not _oak(tips):
			push_error("Incomplete oak canopy")
			return []
	else:
		_conifer(tips)
	var result: Array[ArrayMesh] = []
	for st in _surfaces:
		var mesh := st.commit()
		mesh.set_meta(&"placement_bounds", _bounds)
		result.append(mesh)
	if source.has_meta(&"woodland_sprays"):
		result[0].set_meta(&"woodland_sprays", true)
	return result


func _oak(tips: PackedVector3Array) -> bool:
	# Group nearby shoots before stacking five flattened layers on each.
	var tiers := Tiers.new()
	var groups := {}
	var radius := _bounds.size.y * 0.22
	for tip in tips:
		var cell := Vector3i(((tip - _bounds.get_center()) / (radius * 1.5)).round())
		groups.get_or_add(cell, []).append(tip)
	for group: Array in groups.values():
		var center := Vector3.ZERO
		for tip: Vector3 in group:
			center += tip
		center /= group.size()
		tiers.stack(center, radius * clampf(0.67 + group.size() * 0.045, 0.72, 1.35), _rng)
	return tiers.scatter(_rng, _card, COUNTS.oak) == COUNTS.oak


func _conifer(tips: PackedVector3Array) -> void:
	# Preserve the pine whorls and narrow upright sprays of the cypress.
	var size := Vector3(0.45, 0.31, 0.45) if _species == "pine" else Vector3(0.19, 0.38, 0.19)
	for i in COUNTS[_species]:
		var center := tips[i % tips.size()]
		var outward := (center - _bounds.get_center()) * Vector3(1, 0, 1)
		var offset := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
		var normal := (offset + outward.normalized() * 0.65 + Vector3.UP * 0.35).normalized()
		_card(center + offset * size, center, size, normal)


func _card(mid: Vector3, center: Vector3, size: Vector3, normal: Vector3) -> void:
	var high := smoothstep(_bounds.position.y, _bounds.end.y, center.y)
	var light := lerpf(0.60, 1.0, high) * _rng.randf_range(0.93, 1.07)
	var pigment: Color = PIGMENT[_species].srgb_to_linear() * light
	var width := _rng.randf_range(0.46, 0.67)
	if _species != "oak":
		width *= 1.36 if _species == "pine" else 0.82
	var tile := _rng.randi_range(0, 1) + (0 if _species == "oak" else 6)
	var along := ((mid - center) * Vector3(1, 0, 1)).normalized() + normal * 0.36 + Vector3.DOWN * 0.24
	along = along.normalized()
	var across := along.cross(Vector3.UP).normalized().rotated(along, _rng.randf_range(-1.3, 1.3))
	var local := (mid - center) / (size * size)
	for level in 3:
		var stride := 1 << (2 * level)
		if _index % stride != 0:
			continue
		var st := _surfaces[level]
		var scale: float = width * [1.0, 1.66, 2.68][level]
		var first := 4 * (_index / stride)
		st.set_custom(0, Color(mid.x, mid.y, mid.z, scale))
		st.set_normal(normal)
		st.set_uv2(Vector2(4, tile))
		for uv: Vector2 in UVS:
			var delta := along * (uv.x - 0.5) + across * (uv.y - 0.5)
			var facing := (local + delta * width / (size * size)).normalized().y
			var tint := pigment * lerpf(0.34, 1.0, smoothstep(-0.8, 0.85, facing))
			tint.a = 1.0
			st.set_color(tint)
			st.set_uv(uv)
			st.add_vertex(mid + delta * scale)
		for corner in [0, 1, 2, 0, 2, 3]:
			st.add_index(first + corner)
	_index += 1
