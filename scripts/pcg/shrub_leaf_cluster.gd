extends RefCounted

## Shrub shoot geometry. Profiles give half-widths at seven shared
## stations along the midrib, relative to the widest point of the blade.
enum Shape { ELLIPTIC, OBOVATE, ACUMINATE, BLEND }

const Cards := preload("res://scripts/environment/tree_cards.gd")
const Parts := preload("res://scripts/gen/kingdom_parts.gd")
const STATIONS := [0.075, 0.21, 0.38, 0.55, 0.74, 0.90, 0.975]
const PROFILES := [
	[0.42, 0.77, 0.97, 1.00, 0.88, 0.56, 0.24],
	[0.14, 0.38, 0.66, 0.90, 1.00, 0.79, 0.39],
	[0.37, 0.81, 1.00, 0.91, 0.55, 0.17, 0.039],
]
# Azimuth, blade length in metres, tip lift, roll. Lower leaves reach
# between the four mature blades. The last pair are opening new growth.
const SHOOT := [
	Vector4(14, 0.210, -0.32, 0.18),
	Vector4(141, 0.203, -0.24, -0.15),
	Vector4(267, 0.192, -0.35, 0.08),
	Vector4(54, 0.186, 0.02, -0.22),
	Vector4(110, 0.161, 0.17, 0.15),
	Vector4(202, 0.195, 0.08, -0.12),
	Vector4(319, 0.188, 0.04, 0.20),
	Vector4(159, 0.124, 0.46, 0.08),
	Vector4(349, 0.119, 0.58, -0.13),
]


static func build(shape: Shape) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var indices: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	append(st, indices, 0, shape, Transform3D.IDENTITY)
	var arrays := st.commit_to_arrays()
	arrays[Mesh.ARRAY_INDEX] = indices[0]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {0.042: indices[1], 0.105: indices[2]})
	return mesh


## Append a shoot directly to the parent mesh, without per-branch surfaces.
static func append(st: SurfaceTool, indices: Array[PackedInt32Array], start: int, shape: Shape,
		pose: Transform3D, light := 1.0, lower_count := 3) -> int:
	var blend := shape == Shape.BLEND
	var first := start
	var rotation := pose.basis.orthonormalized()
	# Submit raised buds before the broad blades underneath them.
	for i in range(SHOOT.size() - 1, -1, -1):
		if i < 3 and i >= lower_count:
			continue
		var layer := 0 if i < 3 else (1 if i < 7 else 2)
		var spec: Vector4 = SHOOT[i]
		var ray := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(spec.x))
		# Shorten only blades reaching back into the plant. A centred shoot
		# (including the standalone leaf study) retains its full outline.
		var inward := -Vector3(pose.origin.x, 0, pose.origin.z).dot(rotation * ray)
		var crowded := smoothstep(0.16, 0.32, inward) if layer == 1 else 0.0
		spec.y *= 1.0 - 0.06 * crowded
		var side := ray.cross(Vector3.UP).rotated(ray, spec.w)
		var tint := Parts.PINE.lerp(Cards.PIGMENT.oak, [0.49, 0.84, 1.0][layer]).srgb_to_linear()
		tint *= [0.91, 0.93, 1.06][layer]
		var slope := spec.z + (layer - 1) * 0.09
		# Keep broad mature leaf silhouettes, simplify short buds and drooping leaves.
		var detailed := blend and layer == 1 and crowded < 0.5
		tint *= light
		if blend:
			tint = tint.lerp(Parts.PINE.srgb_to_linear() * 4.1 * light, 0.38)
		var profile: Array = PROFILES[Shape.ELLIPTIC if blend else shape]
		if blend:
			st.set_tangent(Plane(rotation * side, 1.0))
			st.set_uv2(Vector2(0.5, 0.0))
		_point(st, pose.origin, rotation.y, tint * 0.32)
		for j in STATIONS.size() + (3 if detailed else 0):
			var t: float = STATIONS[j] if j < 7 else [0.137, 0.646, 0.825][j - 7]
			var width: float
			if j >= 7:
				# Additional outline samples on the rounded shoulders.
				width = [0.613, 0.903, 0.598][j - 7]
			elif blend:
				width = lerpf(profile[j], PROFILES[Shape.ACUMINATE][j], 0.30)
			else:
				width = profile[j]
			var half_width := width * 0.322 * spec.y
			var lift := slope * t + 0.52 * t * (1.0 - t)
			var center := (ray * t + Vector3.UP * lift) * spec.y
			var normal := side.cross(ray + Vector3.UP * (slope + 0.52 * (1.0 - 2.0 * t))).normalized()
			var brightness := lerpf(0.63, 1.07, smoothstep(0.0, 0.85, t))
			for k in range(-1, 2):
				if k == 0 and (j % 2 == 0 or j >= 7):
					continue
				if blend:
					st.set_uv2(Vector2(0.5 + 0.48 * width * k, t))
				var wing := side * k
				var p := center + (wing - Vector3.UP * absf(k) * 0.15) * half_width
				var n := (normal + wing * 0.24 + ray * 0.16 + Vector3.UP * 0.22).normalized()
				_point(st, pose * p, rotation * n, tint * brightness * (1.0 if k == 0 else 0.79))
		if blend:
			st.set_uv2(Vector2(0.5, 1.0))
		_point(st, pose * ((ray + Vector3.UP * slope) * spec.y),
				rotation * (Vector3.UP + ray * (0.65 - slope)).normalized(), tint * 0.88)
		# The two-sided material draws backs without mirrored index buffers.
		# Index each side from the shared midrib (0, 4, 9, 14, tip).
		for edge in [[1, 3, 6, 8, 11, 13, 16], [2, 5, 7, 10, 12, 15, 17]]:
			var wing := PackedInt32Array()
			if detailed:
				var extra := 18 if edge[0] == 1 else 19
				# Split only boundary triangles. Midrib and LOD samples stay shared.
				wing = PackedInt32Array([0, 4, edge[0], edge[0], 4, extra, extra, 4, edge[1],
						edge[1], 4, edge[2], 4, 9, edge[2], edge[2], 9, edge[3],
						edge[3], 9, extra + 2, extra + 2, 9, edge[4], 9, 14, edge[4],
						edge[4], 14, extra + 4, extra + 4, 14, edge[5], edge[5], 14, edge[6],
						edge[6], 14, 24])
			else:
				wing = PackedInt32Array([0, 4, edge[0], edge[0], 4, edge[1],
						edge[1], 4, edge[2], 4, 9, edge[2], edge[2], 9, edge[3],
						edge[3], 9, edge[4], 9, 14, edge[4], edge[4], 14, edge[5],
						edge[5], 14, edge[6], edge[6], 14, 18])
			if edge[0] == 1:
				wing.reverse()
			for index in wing:
				indices[0].append(first + index)
		# Reuse existing edge samples at distance, keeping every blade tip.
		var tip_index := 24 if detailed else 18
		for index in [0, 3, 5, 5, 3, 13, 5, 13, 15, 15, 13, tip_index]:
			indices[1].append(first + index)
		for index in [0, 8, 10, 10, 8, tip_index]:
			indices[2].append(first + index)
		first += tip_index + 1
	return first


static func _point(st: SurfaceTool, pos: Vector3, normal: Vector3, color: Color) -> void:
	st.set_normal(normal)
	st.set_color(color)
	st.set_uv(Vector2(maxf(pos.y, 0.0) * 0.055, 1.0))
	st.add_vertex(pos)
