extends RefCounted

## Two understory habits. Bake once per recipe, sharing the terrain cell batches.
const Cards := preload("res://scripts/environment/tree_cards.gd")
const Parts := preload("res://scripts/gen/kingdom_parts.gd")
const Cluster := preload("res://scripts/pcg/shrub_leaf_cluster.gd")
const Wildflower := preload("res://scripts/pcg/wildflower.gd")
const LEAF := Cards.PIGMENT.oak
const UP := Vector3.UP

var _rng := RandomNumberGenerator.new()
var _st := SurfaceTool.new()
var _indices: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
var _next := 0
var _sprays := 0
var _tips: Dictionary[Vector3, int] = {}
var _sockets: Array[Vector3] = []


func build(rounded: bool) -> Dictionary:
	_rng.seed = 8733 if rounded else 2843
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if rounded:
		_st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
		_crown()
	else:
		_branches()
	var arrays := _st.commit_to_arrays()
	if rounded:
		# Only the sprays carrying a socket pivot at their center. Each
		# persistent spray has three consecutive four-vertex cards.
		var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		for tip in _sockets:
			var start := _tips[tip]
			for j in range(start, start + 12):
				uv2[j].x = 5.0
	var flags := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT if rounded else 0
	arrays[Mesh.ARRAY_INDEX] = _indices[0]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {0.042: _indices[1], 0.105: _indices[2]}, flags)
	return {"mesh": mesh, "solid": null, "grass": false}


func _vertex(p: Vector3, normal: Vector3, tint: Color) -> void:
	_st.set_tangent(Plane(normal.cross(UP).normalized(), 1.0))
	_st.set_uv2(Vector2.ZERO)
	_st.set_normal(normal)
	_st.set_color(tint)
	_st.set_uv(Vector2(maxf(p.y, 0.0) * 0.055, 0))
	_st.add_vertex(p)
	_next += 1


func _stem(a: Vector3, b: Vector3, width: float, taper: float) -> void:
	var first := _next
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.RIGHT).normalized()
	for i in 3:
		var n := side.rotated(axis, TAU * i / 3)
		_vertex(a + n * width, n, Parts.OAK.srgb_to_linear())
		_vertex(b + n * taper, n, Parts.EDGE.srgb_to_linear())
	for i in 3:
		var j := 2 * i
		var k := (j + 2) % 6
		for level in 3:
			for idx: int in [j, j + 1, k, k, j + 1, k + 1]:
				_indices[level].append(first + idx)


func _branches() -> void:
	# Keep seeded growth order independent of drawing order. The camera usually
	# sees the upper tier first; let those leaves occlude lower shoots and wood.
	var shoots: Array[Transform3D] = []
	var stems: Array[Vector3] = []
	# Broad lower skirt with a smaller, offset upper tier. The low shoots
	# start with their longest blade pointing out to break the silhouette.
	for i in 10:
		var ring := i < 6
		var angle := (i * TAU / 6.0 if ring else (i - 6) * TAU / 3.0 + 0.57)
		var ray := Vector3.RIGHT.rotated(UP, angle + _rng.randf_range(-0.19, 0.19))
		var reach := _rng.randf_range(0.395, 0.49) if ring else _rng.randf_range(0.20, 0.285)
		var height := _rng.randf_range(0.235, 0.31) if ring else _rng.randf_range(0.37, 0.455)
		if i == 9:
			reach = 0.045
			height = 0.515
		var foot := ray * 0.038 - UP * 0.042
		var tip := ray * reach + UP * height
		var bend := ray * reach * 0.68 + UP * height * 0.34
		stems.append_array([foot, bend, tip])
		var tilt := Quaternion(UP, (UP + ray * (0.30 if ring else 0.14)).normalized())
		var yaw := angle + _rng.randf_range(-0.52, 0.39)
		var size := _rng.randf_range(1.10, 1.29) if ring else _rng.randf_range(1.22, 1.35)
		shoots.append(Transform3D(Basis(tilt) * Basis(UP, yaw).scaled(Vector3.ONE * size), tip))
	for i in range(shoots.size() - 1, -1, -1):
		var pose := shoots[i]
		# The two inward, drooping leaves on each outer shoot would be buried.
		var light := lerpf(0.54, 0.95, smoothstep(0.21, 0.52, pose.origin.y))
		_next = Cluster.append(_st, _indices, _next, Cluster.Shape.BLEND, pose, light, 1 if i < 6 else 0)
	for i in range(0, stems.size(), 3):
		_stem(stems[i], stems[i + 1], 0.014, 0.009)
		_stem(stems[i + 1], stems[i + 2], 0.009, 0.003)


func _crown() -> void:
	var tiers := Cards.Tiers.new()
	tiers.stack(UP * 0.535, 0.303, _rng)
	for i in 5:
		var ray := Vector3.RIGHT.rotated(UP, TAU * i / 5)
		tiers.stack(ray * 0.269 + UP * _rng.randf_range(0.216, 0.414), _rng.randf_range(0.229, 0.278), _rng)
	tiers.scatter(_rng, _spray, 480)
	_blossoms()


func _blossoms() -> void:
	# Sample the outer envelope in staggered directions after all leaf RNG.
	# Anchor to persistent spray centers, never to camera-facing corners.
	var flowers := Wildflower.new(_st, _indices, _next)
	var poses: Array[Transform3D] = []
	for i in 5:
		var ray := Vector3.RIGHT.rotated(UP, i * 2.4)
		var axis := (ray + UP * _rng.randf_range(0.32, 1.15)).normalized()
		var best := -INF
		var tip := Vector3.ZERO
		for p in _tips:
			var score := axis.dot(p)
			if score <= best:
				continue
			if _too_close(p):
				continue
			best = score
			tip = p
		if best == -INF:
			continue
		_sockets.append(tip)
		var tilt := Basis(Quaternion(UP, axis)) * Basis(UP, _rng.randf_range(0, TAU))
		var size := _rng.randf_range(0.72, 0.9)
		poses.append(Transform3D(tilt.scaled(Vector3.ONE * size), tip))
	# Keep the original five positions available. A bit per flower chooses
	# another exposed spray without adding geometry or an instance batch.
	for i in poses.size():
		var socket := poses[i]
		var alternate := socket.origin
		var best := -INF
		for p: Vector3 in _tips:
			if p.distance_squared_to(socket.origin) > 0.36 * 0.36 or _too_close(p):
				continue
			var score := p.dot(socket.basis.y)
			if score > best:
				alternate = p
				best = score
		if alternate != socket.origin:
			_sockets.append(alternate)
		var delta := alternate - socket.origin
		_st.set_custom(0, Color(delta.x, delta.y, delta.z, 1 << i))
		flowers.append_blossom(socket, Parts.PARCHMENT.lightened(0.62), 0.078)


func _too_close(point: Vector3) -> bool:
	for tip in _sockets:
		if point.distance_squared_to(tip) < 0.21 * 0.21:
			return true
	return false


# Same oak atlas and canopy shader contract. Retain the same anchors as
# distance increases, broadening the surviving sprays to maintain coverage.
func _spray(p: Vector3, center: Vector3, size: Vector3, normal: Vector3) -> void:
	if _sprays % 4 == 0 and p.y > 0.25:
		_tips[p] = _next
	var outer := ((p - UP * 0.34) / Vector3(0.5, 0.39, 0.5)).normalized()
	var local := ((p - center) / (size * size)).normalized()
	var n := outer.lerp(local, 0.52).lerp(normal, 0.22).normalized()
	var width := _rng.randf_range(0.168, 0.225)
	var light := lerpf(0.38, 0.87, smoothstep(0.01, 0.66, p.y)) * _rng.randf_range(0.78, 1.13)
	var tile := _rng.randi_range(0, 1)
	var along := (p - center).normalized()
	var side := along.cross(UP).normalized()
	for level in 3:
		if _sprays % (1 << level) != 0:
			break
		var span := width * pow(1.32, level)
		_st.set_custom(0, Color(p.x, p.y, p.z, span))
		_st.set_normal(n)
		_st.set_uv2(Vector2(4, tile))
		for uv: Vector2 in Cards.UVS:
			var d := (along * (uv.x - 0.5) + side * (uv.y - 0.5)) * span
			var face := ((p + d - center) / (size * size)).normalized().y
			_st.set_color(Parts.PINE.lerp(LEAF, 0.76).srgb_to_linear() * light * lerpf(0.41, 1.0, smoothstep(-0.8, 0.85, face)))
			_st.set_uv(uv)
			_st.add_vertex(p + d)
		for idx in [0, 1, 2, 0, 2, 3]:
			_indices[level].append(_next + idx)
		_next += 4
	_sprays += 1
