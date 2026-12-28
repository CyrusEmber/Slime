extends RefCounted

## Convert the recipe's branch tips into a shared pool of canopy cards.
## Keep the source bounds for PCG placement and the original far silhouettes.
const Tiers = preload("res://scripts/environment/canopy_tiers.gd")
const UVS := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
const COUNTS := {"oak": 1668, "pine": 960, "cypress": 540}
const LEADER_INTERVAL := 41
const PIGMENT := {"oak": Color(0.57, 0.67, 0.31), "pine": Color("637b43"), "cypress": Color("597238")}

var _rng := RandomNumberGenerator.new()
var _surfaces: Array[SurfaceTool] = []
var _heights := PackedFloat32Array()
var _bounds: AABB
var _species: String
var _card_scale: float
var _index := 0


## Accumulate source extrema and ordered blade centers during deformation.
## Only the coarse surface survives the runtime bake.
class Samples:
	var tips := PackedVector3Array()
	var minimum := Vector3.INF
	var maximum := -Vector3.INF

	func include(point: Vector3) -> void:
		minimum = minimum.min(point)
		maximum = maximum.max(point)

	func blade(vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
		var box := AABB(vertices[indices[0]], Vector3.ZERO)
		for index in indices:
			var point := vertices[index]
			include(point)
			box = box.expand(point)
		tips.append(box.get_center())

	func attach(mesh: ArrayMesh) -> void:
		mesh.set_meta(&"placement_bounds", AABB(minimum, maximum - minimum))
		if not tips.is_empty():
			mesh.set_meta(&"spray_tips", tips)


func build(source: ArrayMesh, species: String, seed_value: int, shape: Dictionary = {}) -> Array[ArrayMesh]:
	_species = "pine" if species == "shore_pine" else species
	_card_scale = shape.get("card_scale", 0.82 if species == "cypress" else 1.0)
	_bounds = source.get_meta(&"placement_bounds", source.get_aabb())
	_rng.seed = seed_value
	for level in 3:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
		_surfaces.append(st)
	if species == "willow":
		_willow(source.get_meta(&"willow_arcs"))
	elif _species == "pine":
		_pine(source.get_meta(&"pine_whorls"), shape)
	else:
		var tips: PackedVector3Array = source.get_meta(&"spray_tips", PackedVector3Array())
		if tips.is_empty():
			# The mature oak uses its one shared mesh directly.
			var points: PackedVector3Array = source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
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
			_cypress(tips)
	var result: Array[ArrayMesh] = []
	# Draw upper sprays first for the sun and elevated cameras. Only the
	# index order changes. Coarser tiers still sample the original vertices.
	var order: Array[int] = []
	order.assign(range(_heights.size()))
	order.sort_custom(_higher)
	for level in _surfaces.size():
		var st := _surfaces[level]
		var stride := 1 << (2 * level)
		for card in order:
			if card % stride != 0:
				continue
			var first := 4 * (card / stride)
			for corner in [0, 1, 2, 0, 2, 3]:
				st.add_index(first + corner)
		var mesh := st.commit()
		mesh.set_meta(&"placement_bounds", _bounds)
		result.append(mesh)
	if source.has_meta(&"woodland_sprays"):
		result[0].set_meta(&"woodland_sprays", true)
	return result


func _higher(a: int, b: int) -> bool:
	return a < b if _heights[a] == _heights[b] else _heights[a] > _heights[b]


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


## Fill the sparsest subset first. Visit each tier before returning to it,
## stepping around each ring in both halves before filling adjacent gaps.
static func pine_order(whorls: Array[PackedVector3Array]) -> Array[Vector2i]:
	var cycle: Array[Vector2i] = []
	for turn in whorls[0].size() / 2:
		for tier in whorls.size():
			var count := whorls[tier].size() / 2
			if turn < count:
				var spoke := (turn / 2 + (turn % 2) * ((count + 1) / 2)) % count
				cycle.append(Vector2i(tier, spoke))
	var order: Array[Vector2i] = []
	order.resize(COUNTS.pine)
	var next := 0
	for stride: int in [16, 4, 1]:
		for i in range(0, COUNTS.pine, stride):
			if stride < 16 and i % (stride * 4) == 0:
				continue
			order[i] = cycle[next % cycle.size()]
			if i % LEADER_INTERVAL != 0:
				next += 1
	return order


func _pine(whorls: Array[PackedVector3Array], shape: Dictionary) -> void:
	var order := pine_order(whorls)
	var leader := whorls[-1][-2]
	var droop := float(shape.get("droop", 0.16))
	var width := float(shape.get("spray_spread", 0.26))
	var taper := float(shape.get("taper", 0.60))
	for i in COUNTS.pine:
		var branches := whorls[order[i].x]
		var arm := order[i].y * 2
		var root := branches[arm]
		var tip := branches[arm + 1]
		var axis := (tip - root) * Vector3(1, 0, 1)
		var high := smoothstep(_bounds.position.y, _bounds.end.y, root.y)
		var t := fmod(i * 0.618034 + _rng.randf_range(0.0, 0.13), 1.0)
		var side := axis.normalized().cross(Vector3.UP)
		var spread := _rng.randf_range(-1.0, 1.0)
		var center := root + axis * (0.06 + t * 1.19)
		center.y -= axis.length() * (0.06 * t + droop * t * t)
		var mid := center + side * spread * axis.length() * (width - 0.18 * t)
		mid.y += _rng.randf_range(-0.12, 0.15) - absf(spread) * 0.09
		var factor := (1.62 - taper * high) * (1.1 - 0.32 * t)
		if i % LEADER_INTERVAL == 0:
			center = leader.lerp(Vector3(leader.x, _bounds.end.y - 0.12, leader.z), t)
			mid = center + axis.normalized() * (1.0 - t) * 0.32
			factor = 1.05 - 0.60 * t
		var normal := (axis.normalized() + side * spread + Vector3.UP * (0.9 - t)).normalized()
		_card(mid, center, Vector3(0.32, 0.23, 0.32), normal, factor)


func _willow(arcs: PackedVector3Array) -> void:
	for i in range(0, arcs.size(), 3):
		var joint := arcs[i]
		var crest := arcs[i + 1]
		var end := arcs[i + 2]
		var axis := ((crest - joint) * Vector3(1, 0, 1)).normalized()
		var side := axis.cross(Vector3.UP)
		# Interleave samples from the top and fringe at the two coarser levels.
		for j in 17:
			var t := float((j * 7) % 17) / 16.0
			var fall := maxf(0.0, (t - 0.31) / 0.69)
			var center := joint.lerp(crest, t / 0.31)
			if fall > 0.0:
				center = crest.lerp(end, fall) + axis * sin(fall * PI) * 0.18
			var width := lerpf(0.22, 0.025, sqrt(fall))
			var mid := center + side * _rng.randf_range(-width, width)
			mid += axis * _rng.randf_range(-width, width)
			var normal := (axis + Vector3.UP * (1.1 - t) + side * _rng.randf_range(-0.6, 0.6)).normalized()
			_card(mid, center, Vector3(0.24, 0.44, 0.24), normal, 1.57 - 0.66 * t, fall)


func _cypress(tips: PackedVector3Array) -> void:
	var size := Vector3(0.19, 0.38, 0.19)
	for i in COUNTS[_species]:
		var center := tips[i % tips.size()]
		var outward := (center - _bounds.get_center()) * Vector3(1, 0, 1)
		var offset := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
		var normal := (offset + outward.normalized() * 0.65 + Vector3.UP * 0.35).normalized()
		_card(center + offset * size, center, size, normal)


func _card(mid: Vector3, center: Vector3, size: Vector3, normal: Vector3, factor := 1.0, fall := 0.0) -> void:
	var high := smoothstep(_bounds.position.y, _bounds.end.y, center.y)
	var light := lerpf(0.60, 1.0, high) * _rng.randf_range(0.93, 1.07)
	var base: Color = Color("a1be5c") if _species == "willow" else PIGMENT[_species]
	var pigment: Color = base.srgb_to_linear() * light
	var width := _rng.randf_range(0.46, 0.67) * factor * _card_scale
	var tile := _rng.randi_range(0, 1) + (0 if _species == "oak" else 6)
	if _species == "pine":
		tile += 2
	elif _species == "willow":
		tile -= 4
	var along := ((mid - center) * Vector3(1, 0, 1)).normalized() + normal * 0.36 + Vector3.DOWN * 0.24
	along = along.normalized()
	var across := along.cross(Vector3.UP).normalized().rotated(along, _rng.randf_range(-1.3, 1.3))
	var local := (mid - center) / (size * size)
	_heights.append(mid.y)
	for level in 3:
		var stride := 1 << (2 * level)
		if _index % stride != 0:
			continue
		var st := _surfaces[level]
		var scale: float = width * [1.0, 1.66, 2.68][level]
		st.set_custom(0, Color(mid.x, mid.y, mid.z, scale))
		st.set_normal(normal)
		st.set_uv2(Vector2(4, tile))
		for uv: Vector2 in UVS:
			var delta := along * (uv.x - 0.5) + across * (uv.y - 0.5)
			var facing := (local + delta * width / (size * size)).normalized().y
			var tint := pigment * lerpf(0.34, 1.0, smoothstep(-0.8, 0.85, facing))
			tint.a = fall if _species == "willow" else 1.0
			st.set_color(tint)
			st.set_uv(uv)
			st.add_vertex(mid + delta * scale)
	_index += 1
